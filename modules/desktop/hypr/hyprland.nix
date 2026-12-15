{ inputs, ... }:
{
  den.aspects.hyprland =
    { host, ... }:
    {
      nixos = {
        programs.hyprland = {
          enable = true;
        };
        xdg.portal.config.hyprland = {
          default = [
            "hyprland"
            "gtk"
          ];
          "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
          "org.freedesktop.impl.portal.FileChooser" = [
            "luciole"
            "gtk"
          ];
        };
      };

      homeManager =
        {
          pkgs,
          lib,
          config,
          ...
        }:
        let
          # Use upstream packaging with this system's nixpkgs Hyprland.
          hyprexpo = pkgs.callPackage "${inputs.hyprexpo}/default.nix" { };

          isMultiMonitor = host.isMultiMonitor or false;
          scriptsDir = "${config.xdg.configHome}/hypr/scripts";
          scriptEnvironment = [
            "PATH=${
              lib.makeBinPath [
                pkgs.bash
                pkgs.coreutils
                pkgs.dbus
                pkgs.hyprland
                pkgs.jq
                pkgs.socat
                pkgs.systemd
                pkgs.util-linux
                pkgs.xrandr
              ]
            }"
            "HYPRLAND_PRIMARY_OUT=${defaultMonitor}"
            "HYPRLAND_SECONDARY_OUT=${secondaryMonitor}"
            "HYPRLAND_PORTRAIT_OUT=${portraitMonitor}"
          ];

          monitors = host.monitors or { };
          mainMon = monitors.main or { };
          secondaryMon = monitors.secondary or { };
          portraitMon = monitors.portrait or { };
          builtinMon = monitors.builtin or { };

          defaultMonitor = mainMon.name or (builtinMon.name or "");
          secondaryMonitor = secondaryMon.name or "";
          portraitMonitor = portraitMon.name or "";

          mkMonitorAttrs =
            monAttrs:
            {
              output = monAttrs.name or "";
              disabled = false;
              mode = monAttrs.mode or "preferred";
              scale = monAttrs.scale or 1.0;
              position = monAttrs.position or "0x0";
              vrr = monAttrs.vrr or 0;
            }
            // lib.optionalAttrs (monAttrs ? transform) {
              inherit (monAttrs) transform;
            }
            // lib.optionalAttrs (monAttrs.supports_hdr or false) {
              bitdepth = monAttrs.bitdepth or 8;
              cm = monAttrs.cm or "default";
              supports_hdr = if monAttrs.supports_hdr then 1 else 0;
              supports_wide_color = if monAttrs.supports_wide_color or false then 1 else 0;
              sdrbrightness = monAttrs.sdrbrightness or 0.5;
              sdrsaturation = monAttrs.sdrsaturation or 1.0;
              sdr_max_luminance = monAttrs.sdr_max_luminance or 400;
              sdr_min_luminance = monAttrs.sdr_min_luminance or 0.2;
            };

          # Encode host data safely; Lua strings need quoting just like JSON strings.
          toLua =
            value:
            if builtins.isAttrs value then
              "{ "
              + lib.concatStringsSep ", " (
                lib.mapAttrsToList (name: item: "[${builtins.toJSON name}] = ${toLua item}") value
              )
              + " }"
            else if builtins.isList value then
              "{ " + lib.concatMapStringsSep ", " toLua value + " }"
            else if builtins.isBool value then
              if value then "true" else "false"
            else if value == null then
              "nil"
            else
              builtins.toJSON value;

          fallbackMonitor = {
            position = "auto";
          };
          monitorLayouts = {
            default = map mkMonitorAttrs (
              (
                if isMultiMonitor then
                  lib.filter (mon: mon ? name) [
                    mainMon
                    secondaryMon
                    portraitMon
                  ]
                else
                  [ builtinMon ]
              )
              ++ [ fallbackMonitor ]
            );
          }
          // lib.optionalAttrs isMultiMonitor {
            work = [
              {
                output = defaultMonitor;
                disabled = true;
              }
            ]
            ++ map mkMonitorAttrs (
              lib.filter (mon: mon ? name) [
                secondaryMon
                portraitMon
              ]
              ++ [ fallbackMonitor ]
            );
          };
        in
        {
          home.packages = [
            pkgs.jq
            pkgs.socat
            pkgs.util-linux
            pkgs.xrandr
            pkgs.hyprshutdown
            pkgs.dbus
          ];
          # Keep custom Eldritch borders instead of merging Stylix's generated settings.
          stylix.targets.hyprland.enable = false;
          home.pointerCursor.hyprcursor.enable = true;
          wayland.windowManager.hyprland = {
            enable = true;
            # NixOS owns the compositor and matching portal from locked nixpkgs.
            package = null;
            portalPackage = null;
            plugins = [ hyprexpo ];
            # StreamController and other session services need the current outputs.
            systemd.variables = [
              "DISPLAY"
              "HYPRLAND_INSTANCE_SIGNATURE"
              "WAYLAND_DISPLAY"
              "XDG_CURRENT_DESKTOP"
              "XDG_SESSION_TYPE"
              "XDG_SESSION_DESKTOP"
              "HYPRLAND_PRIMARY_OUT"
              "HYPRLAND_SECONDARY_OUT"
              "HYPRLAND_PORTRAIT_OUT"
            ];

            configType = "lua";
            extraConfig = /* lua */ ''
              local mod = "SUPER"
              local multi_monitor = ${toLua isMultiMonitor}
              local is_laptop = ${toLua (host.isLaptop or false)}
              local default_monitor = "${defaultMonitor}"
              local secondary_monitor = "${secondaryMonitor}"
              local portrait_monitor = "${portraitMonitor}"

              hl.env("HYPRLAND_PRIMARY_OUT", default_monitor)
              hl.env("HYPRLAND_SECONDARY_OUT", secondary_monitor)
              hl.env("HYPRLAND_PORTRAIT_OUT", portrait_monitor)

              local monitor_layouts = ${toLua monitorLayouts}

              ---@diagnostic disable-next-line: lowercase-global
              function apply_monitor_layout(name)
                local layout = monitor_layouts[name]
                if layout == nil then
                  error("unknown monitor layout: " .. tostring(name))
                end

                for _, rule in ipairs(layout) do
                  hl.monitor(rule)
                end
              end

              -- -----------------------------------------------------------------------
              -- Monitor helpers
              -- -----------------------------------------------------------------------

              local function is_monitor_active(name)
                local monitors = hl.get_monitors()
                if not monitors then
                  return false
                end
                for _, m in ipairs(monitors) do
                  if m.name == name then
                    return true
                  end
                end
                return false
              end

              local function move_ws_from_hdmi(ws_id)
                if ws_id == 13 then
                  return
                end
                local target
                if ws_id == 2 or ws_id == 12 then
                  target = secondary_monitor
                else
                  target = is_monitor_active(default_monitor) and default_monitor or secondary_monitor
                end
                hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(ws_id), monitor = target, follow = false }))
              end

              local function get_ws_monitor(ws)
                if not ws then
                  return nil
                end
                local m = ws.monitor
                if type(m) == "table" then
                  return m.name
                end
                return m
              end

              local function warp_cursor_to_center()
                local monitors = hl.get_monitors()
                if monitors then
                  for _, m in ipairs(monitors) do
                    if m.focused then
                      hl.dispatch(hl.dsp.cursor.move({ x = m.x + m.width / (2 * m.scale), y = m.y + m.height / (2 * m.scale) }))
                      return
                    end
                  end
                end
              end

              -- -----------------------------------------------------------------------
              -- Environment
              -- -----------------------------------------------------------------------

              hl.env("ENABLE_HDR_WSI", "1")
              hl.env("DXVK_HDR", "1")
              hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
              hl.env("AMD_VULKAN_ICD", "RADV")
              hl.env("GDK_SCALE", "1")
              hl.env("QT_SCALE_FACTOR", "1")
              hl.env("GDK_BACKEND", "wayland,x11,*")
              hl.env("QT_QPA_PLATFORM", "wayland;xcb")
              hl.env("CLUTTER_BACKEND", "wayland")
              hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")
              hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
              hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
              hl.env("XDG_SESSION_TYPE", "wayland")
              hl.env("XDG_SESSION_DESKTOP", "Hyprland")
              hl.env("MOZ_ENABLE_WAYLAND", "1")
              hl.env("EGL_PLATFORM", "wayland")

              -- -----------------------------------------------------------------------
              -- Monitors
              -- -----------------------------------------------------------------------

              apply_monitor_layout("default")

              -- -----------------------------------------------------------------------
              -- Workspace Rules
              -- -----------------------------------------------------------------------

              -- Keep numeric IDs stable for bindings, saved state, and monitor scripts.
              if multi_monitor then
                hl.workspace_rule({ workspace = "1", monitor = default_monitor, default = true })
                hl.workspace_rule({ workspace = "2", monitor = secondary_monitor, default = true })
                hl.workspace_rule({ workspace = "3", monitor = default_monitor })
                hl.workspace_rule({ workspace = "4", monitor = default_monitor })
                hl.workspace_rule({ workspace = "5", monitor = default_monitor })
                hl.workspace_rule({ workspace = "6", monitor = default_monitor, layout = "floating" })
                hl.workspace_rule({ workspace = "7", monitor = default_monitor })
                hl.workspace_rule({ workspace = "8", monitor = default_monitor })
                hl.workspace_rule({ workspace = "9", monitor = default_monitor })
                hl.workspace_rule({ workspace = "10", default_name = "s", monitor = default_monitor })
                hl.workspace_rule({
                  workspace = "11",
                  default_name = "g",
                  monitor = default_monitor,
                  no_rounding = true,
                  decorate = false,
                  no_border = true,
                  no_shadow = true,
                })
                hl.workspace_rule({ workspace = "12", default_name = "t", monitor = secondary_monitor })
                hl.workspace_rule({
                  workspace = "13",
                  default_name = "d",
                  monitor = (portrait_monitor ~= "" and portrait_monitor or default_monitor),
                  default = true,
                  layout = "master",
                  layout_opts = { orientation = "top" },
                })
              else
                hl.workspace_rule({ workspace = "10", default_name = "s" })
                hl.workspace_rule({ workspace = "11", default_name = "g" })
                hl.workspace_rule({ workspace = "12", default_name = "t" })
                hl.workspace_rule({ workspace = "13", default_name = "d" })
              end

              -- -----------------------------------------------------------------------
              -- 1. Applications
              -- -----------------------------------------------------------------------

              hl.bind(mod .. " + SHIFT + q", hl.dsp.exec_cmd("hyprshutdown"), { description = "Shutdown menu" })
              hl.bind(mod .. " + Return", hl.dsp.exec_cmd("kitty"), { description = "Terminal" })
              hl.bind(mod .. " + delete", function()
                warp_cursor_to_center()
                hl.dispatch(hl.dsp.exec_cmd("noctalia msg panel-toggle session"))
              end, { description = "Session menu" })
              hl.bind(
                mod .. " + SHIFT + delete",
                hl.dsp.exec_cmd("noctalia msg session lock"),
                { description = "Lock screen" }
              )
              hl.bind(mod .. " + Space", function()
                warp_cursor_to_center()
                hl.dispatch(hl.dsp.exec_cmd("noctalia msg panel-toggle launcher"))
              end, { description = "Application launcher" })
              hl.bind(mod .. " + v", function()
                warp_cursor_to_center()
                hl.dispatch(hl.dsp.exec_cmd("noctalia msg panel-toggle clipboard"))
              end, { description = "Clipboard history" })
              hl.bind(
                mod .. " + bracketright",
                hl.dsp.exec_cmd("noctalia msg wallpaper-random"),
                { description = "Random wallpaper" }
              )
              hl.bind(mod .. " + b", hl.dsp.exec_cmd("firefox"), { description = "Firefox" })
              hl.bind(
                mod .. " + SHIFT + b",
                hl.dsp.exec_cmd("firefox --private-window"),
                { description = "Firefox private window" }
              )
              hl.bind(mod .. " + e", hl.dsp.exec_cmd("luciole"), { description = "File manager" })
              hl.bind(mod .. " + o", hl.dsp.exec_cmd("obsidian"), { description = "Obsidian" })
              hl.bind(
                mod .. " + Prior",
                hl.dsp.exec_cmd("noctalia msg notification-dnd-toggle"),
                { description = "Toggle notification DND" }
              )
              hl.bind(
                mod .. " + slash",
                hl.dsp.exec_cmd("noctalia msg panel-toggle kenn/keybind-cheatsheet:cheatsheet"),
                { description = "Keybind cheatsheet" }
              )

              -- -----------------------------------------------------------------------
              -- 2. Windows
              -- -----------------------------------------------------------------------

              hl.bind(mod .. " + q", hl.dsp.window.close(), { description = "Close window" })
              hl.bind(mod .. " + SHIFT + Space", function()
                local window = hl.get_active_window()
                if not window then return end
                if window.floating then
                  hl.dispatch(hl.dsp.window.float({ action = "unset", window = window }))
                  return
                end

                hl.dispatch(hl.dsp.window.float({ action = "set", window = window }))
                local monitor = window.monitor
                if not window.floating or not monitor then return end

                -- Floating restores a cached size. Shrink only excess height,
                -- leaving room for Noctalia's reserved area and both borders.
                -- monitor.mode is already in logical, rotated/scaled coordinates.
                local reserved = monitor.reserved
                local border = hl.get_config("general.border_size")
                local max_height = math.max(1, math.floor(
                  monitor.mode.height - reserved.top - reserved.bottom - 2 * border
                ))
                local size = window.size
                if size.y > max_height then
                  hl.dispatch(hl.dsp.window.resize({ x = size.x, y = max_height, window = window }))
                end
                hl.dispatch(hl.dsp.window.center({ window = window }))
              end, { description = "Toggle floating" })
              hl.bind(mod .. " + f", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }), { description = "Toggle maximize" })
              hl.bind(mod .. " + SHIFT + f", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }), { description = "Toggle fullscreen" })
              hl.bind(mod .. " + c", hl.dsp.window.center(), { description = "Center window" })
              hl.bind("ALT + TAB", hl.dsp.focus({ workspace = "previous" }), { description = "Focus previous workspace" })
              hl.bind(mod .. " + TAB", function()
                hl.plugin.hyprexpo.expo("toggle all")
              end, { description = "Workspace overview" })

              hl.config({
                plugin = {
                  hyprexpo = {
                    overview_mode = "auto",
                    columns = 4,
                    dynamic_grid = 1,
                    fill_gaps = 0,
                    skip_empty = 1,
                    show_workspace_names = 1,
                    workspace_method = "center current",
                    gaps_in = 12,
                    gaps_out = 12,
                    tile_rounding = 8,
                    bg_col = "rgb(212337)",
                    label_enable = 1,
                    label_text_mode = "token",
                    label_color_default = "rgb(37f499)",
                    label_color_current = "rgb(37f499)",
                    label_color_focus = "rgb(04d1f9)",
                    label_color_hover = "rgb(a48cf2)",
                    label_bg_enable = 1,
                    show_workspace_numbers = 1,
                    border_width = 3,
                    border_color = "rgb(a48cf2)",
                    border_color_current = "rgb(37f499)",
                    border_color_focus = "rgb(04d1f9)",
                    border_color_hover = "rgb(a48cf2)",
                    keynav_enable = 1,
                    keynav_wrap_h = 0,
                    keynav_wrap_v = 0,
                    -- Let the submap handle explicit workspace-ID shortcuts.
                    number_key_mode = "passthrough",
                  },
                },
              })

              -- -----------------------------------------------------------------------
              -- 3. Workspace Overview
              -- -----------------------------------------------------------------------

              hl.define_submap("hyprexpo", function()
                hl.bind(mod .. " + TAB", function()
                  hl.plugin.hyprexpo.expo("toggle all")
                end, { description = "Workspace overview" })
                hl.bind("escape", function()
                  hl.plugin.hyprexpo.expo("cancel")
                end, { description = "Close workspace overview" })
                hl.bind("return", function()
                  hl.plugin.hyprexpo.kb_confirm()
                end, { description = "Confirm overview selection" })
                -- Native workspace focus also reaches other monitors' overviews.
                local function select_workspace(workspace)
                  hl.plugin.hyprexpo.expo("cancel")
                  hl.dispatch(hl.dsp.focus({ workspace = tostring(workspace) }))
                end
                for workspace = 1, 10 do
                  hl.bind(tostring(workspace % 10), function()
                    select_workspace(workspace)
                  end, { description = "Select workspace " .. workspace })
                end
                for key, workspace in pairs({ s = 10, g = 11, t = 12, d = 13 }) do
                  hl.bind(key, function()
                    select_workspace(workspace)
                  end, { description = "Select workspace " .. workspace })
                end
                for key, direction in pairs({
                  h = "left",
                  Left = "left",
                  j = "down",
                  Down = "down",
                  k = "up",
                  Up = "up",
                  l = "right",
                  Right = "right",
                }) do
                  hl.bind(key, function()
                    hl.plugin.hyprexpo.kb_focus(direction)
                  end, { repeating = true, description = "Focus overview " .. direction })
                end
              end)

              -- -----------------------------------------------------------------------
              -- 4. Focus And Layout
              -- -----------------------------------------------------------------------

              for key, direction in pairs({
                h = "left",
                j = "down",
                k = "up",
                l = "right",
              }) do
                hl.bind(mod .. " + " .. key, hl.dsp.focus({ direction = direction }), { description = "Focus window " .. direction, repeating = true })
                hl.bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ direction = direction }), { description = "Move focused window " .. direction, repeating = true })
              end

              -- Arrow keys focus monitors directly; Shift+arrows still move windows.
              for key, direction in pairs({ Left = "left", Right = "right", Up = "up", Down = "down" }) do
                hl.bind(mod .. " + " .. key, hl.dsp.focus({ monitor = direction:sub(1, 1) }), { description = "Focus monitor " .. direction, repeating = true })
                hl.bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ direction = direction }), { description = "Move focused window to monitor " .. direction, repeating = true })
              end

              hl.bind(mod .. " + m", hl.dsp.layout("swapwithmaster"), { description = "Swap with master" })
              hl.bind(mod .. " + i", hl.dsp.layout("addmaster"), { description = "Add master" })
              hl.bind(mod .. " + r", hl.dsp.submap("resize"), { description = "Resize mode" })
              hl.bind(mod .. " + equal", hl.dsp.layout("mfact +0.05"), { description = "Grow master", repeating = true })
              hl.bind(mod .. " + minus", hl.dsp.layout("mfact -0.05"), { description = "Shrink master", repeating = true })
              hl.bind(mod .. " + mouse:272", function()
                local w = hl.get_active_window()
                if w then
                  local cls = w.class
                  if cls and (cls:match("^steam_app_") or cls == "gamescope" or cls == "wow.exe") then
                    return
                  end
                  hl.dispatch(hl.dsp.window.drag())
                end
              end, { mouse = true, description = "Move window with mouse" })
              hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Resize window with mouse" })

              -- -----------------------------------------------------------------------
              -- 5. Workspaces
              -- -----------------------------------------------------------------------

              for workspace = 1, 10 do
                local key = tostring(workspace % 10)
                hl.bind(mod .. " + " .. key, hl.dsp.focus({ workspace = tostring(workspace) }), { description = "Focus workspace " .. workspace })
                hl.bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = workspace }), { description = "Move window to workspace " .. workspace })
              end
              hl.bind(mod .. " + d", function()
                -- Electron Discord and Discord Phoenix (com.discord.libdiscord)
                -- share this keybind. Prefer the main window, then any
                -- non-popout window, then the Discord workspace.
                local wins = hl.get_windows()
                local fallback = nil
                if wins then
                  for _, w in ipairs(wins) do
                    if w.class == "discord" or w.class == "com.discord.libdiscord" then
                      if w.initial_title == "Discord" then
                        hl.dispatch(hl.dsp.focus({ window = w }))
                        return
                      end
                      if w.initial_title ~= "Discord Popout" and not fallback then
                        fallback = w
                      end
                    end
                  end
                end
                if fallback then
                  hl.dispatch(hl.dsp.focus({ window = fallback }))
                  return
                end
                hl.dispatch(hl.dsp.focus({ workspace = "13" }))
              end, { description = "Discord" })
              hl.bind(mod .. " + s", hl.dsp.focus({ workspace = "10" }), { description = "Steam workspace" })
              hl.bind(mod .. " + g", hl.dsp.focus({ workspace = "11" }), { description = "Games workspace" })
              hl.bind(mod .. " + t", hl.dsp.focus({ workspace = "12" }), { description = "Thunderbird workspace" })

              hl.bind(mod .. " + SHIFT + d", hl.dsp.window.move({ workspace = 13 }), { description = "Move window to Discord" })
              hl.bind(mod .. " + SHIFT + s", hl.dsp.window.move({ workspace = 10 }), { description = "Move window to Steam workspace" })
              hl.bind(mod .. " + SHIFT + g", hl.dsp.window.move({ workspace = 11 }), { description = "Move window to Games workspace" })
              hl.bind(mod .. " + SHIFT + t", hl.dsp.window.move({ workspace = 12 }), { description = "Move window to Thunderbird workspace" })
              hl.bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }), { description = "Next workspace" })
              hl.bind(mod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }), { description = "Previous workspace" })

              -- -----------------------------------------------------------------------
              -- 6. Media And Screenshots
              -- -----------------------------------------------------------------------

              hl.bind(
                "Print",
                hl.dsp.exec_cmd("noctalia msg screenshot-region --freeze-screen --no-annotate --copy-to-clipboard --no-save-to-file"),
                { description = "Screenshot region" }
              )
              hl.bind("SHIFT + Print", hl.dsp.exec_cmd("noctalia msg screenshot-annotate"), { description = "Screenshot annotate" })
              hl.bind("CTRL + Print", hl.dsp.exec_cmd("noctalia msg screenshot-fullscreen all"), { description = "Screenshot all displays" })
              hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+"), { description = "Volume up", repeating = true })
              hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), { description = "Volume down", repeating = true })
              hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { description = "Mute audio" })
              hl.bind(
                "CTRL + XF86AudioRaiseVolume",
                hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SOURCE@ 5%+"),
                { description = "Microphone volume up", repeating = true }
              )
              hl.bind(
                "CTRL + XF86AudioLowerVolume",
                hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SOURCE@ 5%-"),
                { description = "Microphone volume down", repeating = true }
              )
              hl.bind("CTRL + XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { description = "Mute microphone" })
              hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { description = "Play or pause" })
              hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { description = "Previous track" })
              hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { description = "Next track" })
              hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl set +5%"), { description = "Brightness up", repeating = true })
              hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 5%-"), { description = "Brightness down", repeating = true })

              -- -----------------------------------------------------------------------
              -- 7. Resize Mode
              -- -----------------------------------------------------------------------

              hl.define_submap("resize", function()
                hl.bind("escape", hl.dsp.submap("reset"), { description = "Exit resize mode" })
                hl.bind("right", hl.dsp.window.resize({ x = 20, y = 0, relative = true }), { description = "Resize right", repeating = true })
                hl.bind("left", hl.dsp.window.resize({ x = -20, y = 0, relative = true }), { description = "Resize left", repeating = true })
                hl.bind("up", hl.dsp.window.resize({ x = 0, y = 20, relative = true }), { description = "Resize up", repeating = true })
                hl.bind("down", hl.dsp.window.resize({ x = 0, y = -20, relative = true }), { description = "Resize down", repeating = true })
                hl.bind("l", hl.dsp.window.resize({ x = 20, y = 0, relative = true }), { description = "Resize right", repeating = true })
                hl.bind("h", hl.dsp.window.resize({ x = -20, y = 0, relative = true }), { description = "Resize left", repeating = true })
                hl.bind("k", hl.dsp.window.resize({ x = 0, y = 20, relative = true }), { description = "Resize up", repeating = true })
                hl.bind("j", hl.dsp.window.resize({ x = 0, y = -20, relative = true }), { description = "Resize down", repeating = true })
              end)

              -- -----------------------------------------------------------------------
              -- Window Rules
              -- -----------------------------------------------------------------------

              local reminder_size = { "(monitor_w*0.2)", "(monitor_h*0.3)" }
              local reminder_move = { "(monitor_w-(monitor_w*0.2)-10)", "(monitor_h-(monitor_h*0.3)-10)" }
              local floating_max_size = { "(monitor_w*0.8)", "(monitor_h*0.8)" }
              local floating_default_size = { "(monitor_w*0.6)", "(monitor_h*0.6)" }

              -- Copy defaults for every rule so overrides never mutate other rules.
              local function rule_with_defaults(defaults)
                return function(name, match, overrides)
                  local rule = { name = name, match = match }
                  for key, value in pairs(defaults) do
                    rule[key] = value
                  end
                  for key, value in pairs(overrides or {}) do
                    rule[key] = value
                  end
                  hl.window_rule(rule)
                end
              end

              local floating_rule = rule_with_defaults({ float = true, max_size = floating_max_size })
              local game_rule = rule_with_defaults({
                workspace = "11",
                fullscreen = true,
                content = "game",
                render_unfocused = true,
              })
              local battlenet_rule = rule_with_defaults({
                float = false,
                fullscreen = false,
                fullscreen_state = "0 0",
                workspace = "10 silent",
                suppress_event = "fullscreen activatefocus",
                content = "window",
                confine_pointer = false,
                render_unfocused = false,
              })

              hl.window_rule({ name = "suppress-initial-maximize", match = { class = ".*" }, suppress_event = "maximize" })
              hl.window_rule({ name = "wobble-floating-only", match = { float = false }, no_wobble = true })
              -- Firefox extension popups start with the browser title and receive
              -- their extension title after mapping. Static float rules only see
              -- the initial title, so Bitwarden is handled from the title hook.
              floating_rule("blender-file", { initial_title = "File Browser", class = "blender" }, {
                center = true,
                size = floating_default_size,
              })

              floating_rule("xdg-screenshare-picker", { initial_title = "Select what to share" }, {
                center = true,
              })
              floating_rule("satty", { class = "com.gabm.satty" })
              floating_rule("noctalia_settings", { class = "dev.noctalia.Noctalia", title = "Noctalia Settings" }, {
                center = true,
                size = floating_default_size,
              })
              floating_rule("xdgfilepicker", { class = "xdg-desktop-portal-gtk" }, {
                center = true,
                size = floating_default_size,
              })
              hl.window_rule({
                name = "gnomekeyringprompt",
                match = { title = "Unlock Login Keying" },
                float = true,
                pin = true,
              })
              hl.window_rule({ name = "hyprpopup", match = { class = "hyprland-dialog" }, pin = true })
              hl.window_rule({
                name = "thunderbird",
                match = { class = "thunderbird", title = ".* - Mozilla Thunderbird$" },
                workspace = "12 silent",
                suppress_event = "activatefocus",
              })
              hl.window_rule({
                name = "xwaylandhelper",
                match = { xwayland = true, title = "^$", class = "^$", initial_class = "^$", initial_title = "^$" },
                opacity = "0.0",
                float = true,
                no_blur = true,
                suppress_event = "activatefocus",
              })
              hl.window_rule({ name = "discord", match = { class = "discord" }, workspace = "13 silent" })
              hl.window_rule({
                name = "discord-popout",
                match = { class = "discord", initial_title = "Discord Popout" },
                workspace = "2 silent",
              })
              -- Discord Phoenix reports com.discord.libdiscord as its class.
              hl.window_rule({
                name = "discord-phoenix",
                match = { class = "^com\\.discord\\.libdiscord$" },
                workspace = "13 silent",
              })
              hl.window_rule({
                name = "discord-phoenix-popout",
                match = { class = "^com\\.discord\\.libdiscord$", initial_title = "Discord Popout" },
                workspace = "2 silent",
              })
              hl.window_rule({
                name = "streamcontroller",
                match = { class = "com.core447.StreamController" },
                workspace = "special:streamcontroller silent",
              })
              if multi_monitor then
                hl.window_rule({ name = "spotify", match = { class = "spotify" }, workspace = "13 silent" })
              end
              if not multi_monitor then
                hl.window_rule({ name = "spotifyframe", match = { class = "spotify" }, workspace = "12 silent" })
              end

              hl.window_rule({ name = "godot_all", match = { class = "Godot" }, workspace = "6", float = true })
              floating_rule("godot_game", { title = ".*(DEBUG).*", initial_title = "Godot" }, {
                workspace = "11",
                render_unfocused = true,
              })
              hl.window_rule({
                name = "godot_float",
                match = { class = "org.godotengine.*", float = true },
                max_size = floating_max_size,
                center = true,
                size = floating_default_size,
              })

              hl.window_rule({
                name = "game-defaults",
                match = { content = "game" },
                render_unfocused = true,
                confine_pointer = true,
                fullscreen = true,
                no_blur = true,
                no_shadow = true,
                no_glow=true;
                no_wobble=true;
              })
              hl.window_rule({
                name = "steampopup",
                match = { title = "Steamwebhelper" },
                workspace = "10 silent",
                suppress_event = "activatefocus",
              })
              hl.window_rule({
                name = "steamnotification",
                match = { class = "steam", title = "^notificationtoasts" },
                pin = true,
                suppress_event = "activatefocus",
                float = true,
              })
              floating_rule("steamsignin", { initial_title = "Sign in to Steam", initial_class = "steam" }, {
                center = true,
                suppress_event = "activatefocus",
                workspace = "10 silent",
              })
              hl.window_rule({
                name = "steam",
                match = { class = "steam|Steam" },
                workspace = "10 silent",
                suppress_event = "activatefocus",
              })
              game_rule("steamgames", { class = "^steam_app_.*$" })
              floating_rule("lostarksplash", { class = "^steam_app_.*$", initial_title = "SplashScreen" }, {
                center = true,
                fullscreen = false,
                workspace = "11",
                render_unfocused = false,
              })
              game_rule("proton-game", { xdg_tag = "^proton-game$" })
              game_rule("ffxiv", { title = "FINAL FANTASY XIV" }, {
                float = false,
              })
              hl.window_rule({
                name = "gamescopegames",
                match = { class = "gamescope" },
                workspace = "11",
                render_unfocused = true,
              })
              local function wow_rule(name, match)
                hl.window_rule({
                  name = name,
                  match = match,
                  monitor = default_monitor,
                  workspace = "11",
                  fullscreen = true,
                  suppress_event = "fullscreen",
                  content = "game",
                  render_unfocused = true,
                  no_max_size = true,
                  no_anim = true,
                  no_shadow = true,
                  no_dim = true,
                  border_size = 0,
                  no_blur = true,
                  decorate = false,
                  immediate = true,
                  float = false,
                })
              end
              wow_rule("wow", { initial_class = "wow.exe" })
              wow_rule("wowxwayland", { initial_class = "steam_app_0", title = "World of Warcraft" })
              game_rule("ow", { class = "overwatch.exe", initial_title = "Overwatch" }, {
                monitor = default_monitor,
              })
              game_rule("hytale", { title = "Hytale", class = "HytaleClient" })

              battlenet_rule("battlenetxwayland", { title = "^Battle.net.*" })
              hl.window_rule({
                name = "bnetgifts",
                match = { class = "steam_app_0", title = "Gifts" },
                render_unfocused = false,
                float = true,
                fullscreen = false,
                fullscreen_state = "0 0",
                workspace = "10",
                suppress_event = "fullscreen",
              })
              hl.window_rule({
                name = "bnetwhispers",
                match = { title = "Battle.net.*Chats and Groups" },
                render_unfocused = false,
                float = true,
                fullscreen = false,
                fullscreen_state = "0 0",
                workspace = "10",
                suppress_event = "fullscreen",
              })
              hl.window_rule({
                name = "bnettrayiconwindow",
                match = { initial_class = "explorer.exe" },
                float = true,
                size = { "25", "25" },
                move = reminder_move,
                fullscreen = false,
                workspace = "10 silent",
                suppress_event = "fullscreen activatefocus",
              })
              battlenet_rule("battlenet", { initial_class = "battle.net.exe" })
              hl.window_rule({
                name = "bnetsettings",
                match = { title = "Battle.net Settings", class = "steam_app_.*" },
                render_unfocused = false,
                pin = true,
              })

              floating_rule("thunderbird-reminder", { class = "^(thunderbird|org\\.mozilla\\.Thunderbird)$", title = "^.*Reminder.*$" }, {
                suppress_event = "activatefocus",
                pin = true,
                size = reminder_size,
                move = reminder_move,
              })
              hl.window_rule({ name = "kittydropdown", match = { class = "kittyquick" }, float = true, pin = true })
              floating_rule("pip", { class = "firefox", title = "Picture-in-Picture" }, {
                suppress_event = "activatefocus",
                pin = true,
                size = reminder_size,
                move = reminder_move,
                no_initial_focus = true,
              })
              floating_rule("sgdbooppopup", { class = "SGDBoop" })

              -- -----------------------------------------------------------------------
              -- Layer Rules
              -- -----------------------------------------------------------------------

              hl.layer_rule({
                name = "noctaliahide",
                match = { namespace = "^noctalia-notification$" },
                no_screen_share = true,
              })

              -- -----------------------------------------------------------------------
              -- Core Hyprland Settings
              -- -----------------------------------------------------------------------

              hl.config({
                input = {
                  follow_mouse = 1,
                  sensitivity = 0,
                  scroll_factor = 1.0,
                },

                general = {
                  gaps_in = 5,
                  gaps_out = 8,
                  border_size = 3,
                  resize_on_border = true,
                  layout = "master",
                  extend_border_grab_area = 3,
                  hover_icon_on_border = false,
                  col = {
                    active_border = {
                      colors = { "rgb(37f499)", "rgb(04d1f9)" },
                      angle = 90,
                    },
                    inactive_border = "rgb(a48cf2)",
                    nogroup_border = "rgb(a48cf2)",
                    nogroup_border_active = "rgba(36F498FF)",
                  },
                },

                animations = {
                  enabled = true,
                  workspace_wraparound = true,
                },

                master = {
                  new_status = "slave",
                  new_on_top = false,
                  allow_small_split = false,
                  mfact = 0.60,
                },

                decoration = {
                  rounding = 8,
                  glow = {
                    enabled = true,
                    range = 8,
                    render_power = 3,
                    color = { colors = { "rgba(37f49940)", "rgba(04d1f940)" }, angle = 90 },
                    color_inactive = "rgba(00000000)",
                  },
                  motion_blur = { enabled = true, samples = 7 },
                  dim_inactive = true,
                  dim_strength = 5.0e-2,
                  blur = {
                    enabled = true,
                    size = 1,
                    passes = 1,
                    new_optimizations = true,
                    ignore_opacity = true,
                    xray = false,
                  },
                  shadow = {
                    enabled = true,
                    range = 4,
                    render_power = 3,
                    color = "rgb(212337)",
                  },
                },

                render = {
                  direct_scanout = 2,
                  cm_auto_hdr = 0,
                  non_shader_cm = 2,
                },

                misc = {
                  disable_hyprland_logo = false,
                  animate_manual_resizes = true,
                  focus_on_activate = true,
                  mouse_move_enables_dpms = true,
                  key_press_enables_dpms = true,
                  session_lock_xray = true,
                  allow_session_lock_restore = true,
                },

                xwayland = {
                  force_zero_scaling = true,
                },

                debug = {
                  disable_logs = false,
                },

                ecosystem = {
                  no_update_news = true,
                  no_donation_nag = true,
                },

                cursor = {
                  sync_gsettings_theme = true,
                  no_break_fs_vrr = 2,
                  min_refresh_rate = 60,
                  enable_hyprcursor = true,
                  warp_on_change_workspace = 1,
                  warp_on_monitor_change = 1,
                  no_hardware_cursors = 1,
                },
              })

              if multi_monitor then
                hl.config({ cursor = { default_monitor = default_monitor } })
              end
              hl.config({
                cursor = { warp_on_monitor_change = 1 },
                misc = { new_float_force_onscreen = 2, float_force_onscreen = 2 },
                decoration = {
                  wobble = { enabled = true, intensity = 1.0, mesh = 16 },
                  blur = { variant = "haze", haze={intensity=1.0, iridescence=1.0 }},
                },
              })
              if is_laptop then
                hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
              end

              hl.device({ name = "logitech-wireless-mouse-pid:4099-mouse", scroll_factor = 0.8 })

              -- Firm springs for window geometry; quick Bezier transitions for opacity and workspaces.
              -- https://wiki.hypr.land/configuring/core/animations/
              hl.curve("responsive", { type = "spring", mass = 1, stiffness = 400, damping = 32 })
              hl.curve("smoothOut", { type = "bezier", points = { { 0.16, 1 }, { 0.3, 1 } } })
              hl.curve("quickOut", { type = "bezier", points = { { 0.3, 0 }, { 0.8, 0.15 } } })

              -- Bezier durations are in deciseconds: 1 = 100 ms.
              hl.animation({ leaf = "global", enabled = true, speed = 2, bezier = "smoothOut" })
              hl.animation({ leaf = "windows", enabled = true, speed = 2.2, spring = "responsive" })
              hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.4, spring = "responsive", style = "popin 92%" })
              hl.animation({ leaf = "windowsMove", enabled = true, speed = 2.2, spring = "responsive" })
              hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.4, bezier = "quickOut", style = "popin 96%" })

              -- Children inherit these fades, avoiding the previous long opacity tails.
              hl.animation({ leaf = "fade", enabled = true, speed = 1.5, bezier = "smoothOut" })
              hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.2, bezier = "quickOut" })
              hl.animation({ leaf = "layers", enabled = true, speed = 2, bezier = "smoothOut", style = "popin 96%" })
              hl.animation({ leaf = "layersOut", enabled = true, speed = 1.4, bezier = "quickOut", style = "popin 96%" })
              hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.2, bezier = "quickOut" })
              hl.animation({ leaf = "border", enabled = true, speed = 1.5, bezier = "smoothOut" })

              hl.animation({ leaf = "workspaces", enabled = true, speed = 2.2, bezier = "smoothOut", style = "slidefade 12%" })
              hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 2, bezier = "smoothOut", style = "slidefadevert 12%" })
              hl.animation({ leaf = "zoomFactor", enabled = true, speed = 2, bezier = "smoothOut" })
              hl.animation({ leaf = "monitorAdded", enabled = true, speed = 2, bezier = "smoothOut" })

              -- Keep the desktop border loop; avoid continuous redraw on battery.
              hl.curve("linear", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })
              if not is_laptop then
                hl.animation({ leaf = "borderangle", enabled = true, speed = 100, bezier = "linear", style = "loop" })
              end

              -- -----------------------------------------------------------------------
              -- Event Hooks
              -- -----------------------------------------------------------------------

              -- Firefox creates extension popups with the browser title and only
              -- changes it to the extension title after mapping. Static window
              -- rules see the initial title, so float Bitwarden here instead.
              local bitwarden_popups = {}
              local function float_bitwarden_popup(w)
                if not w or w.class ~= "firefox" or bitwarden_popups[w.address] then
                  return
                end
                if not w.title or not w.title:match("^Extension:.*Bitwarden") then
                  return
                end

                bitwarden_popups[w.address] = true
                hl.dispatch(hl.dsp.window.float({ action = "set", window = w }))
                hl.dispatch(hl.dsp.window.center({ window = w }))
              end

              hl.on("window.title", float_bitwarden_popup)

              hl.on("window.open", function(w)
                float_bitwarden_popup(w)

                local ws = w.workspace
                if multi_monitor and ws and get_ws_monitor(ws) == portrait_monitor and ws.id ~= 13 then
                  move_ws_from_hdmi(ws.id)
                end
              end)

              hl.on("window.move_to_workspace", function(w, ws)
                if multi_monitor and ws and get_ws_monitor(ws) == portrait_monitor and ws.id ~= 13 then
                  move_ws_from_hdmi(ws.id)
                end
              end)

              hl.on("workspace.active", function(ws)
                if not multi_monitor or not ws then
                  return
                end

                local mon = get_ws_monitor(ws)
                if mon == portrait_monitor and ws.id ~= 13 then
                  move_ws_from_hdmi(ws.id)
                end
              end)

              hl.on("monitor.added", function()
                if not multi_monitor then
                  return
                end
                local workspaces = hl.get_workspaces()
                if not workspaces then
                  return
                end
                for _, ws in ipairs(workspaces) do
                  local mon = get_ws_monitor(ws)
                  if mon == portrait_monitor and ws.id ~= 13 then
                    move_ws_from_hdmi(ws.id)
                  end
                end
                -- Delayed full restore to catch workspaces Hyprland shuffles
                -- onto wrong monitors after all monitors settle (session-lock
                -- restore, post-resume reallocation, etc.).
                hl.exec_cmd(
                  '(sleep 2 && ${scriptsDir}/restore-monitor-layout.sh "${defaultMonitor}" "${secondaryMonitor}" "${portraitMonitor}") &'
                )
              end)

              hl.on("hyprland.start", function()
                hl.exec_cmd("noctalia")
                if multi_monitor then
                  hl.exec_cmd('${scriptsDir}/restore-monitor-layout.sh "${defaultMonitor}" "${secondaryMonitor}" "${portraitMonitor}"')
                end
                hl.exec_cmd("systemctl --user restart xdg-desktop-portal.service xdg-desktop-portal-hyprland.service")
                hl.exec_cmd("hyprctl setcursor ${config.stylix.cursor.name} ${toString config.stylix.cursor.size}")
                if multi_monitor then
                  hl.exec_cmd("xrandr --output " .. default_monitor .. " --primary")
                end
                -- Steam is started by its session service after environment import.
                hl.exec_cmd("firefox", { workspace = "2 silent" })
                hl.exec_cmd("spotify", { workspace = multi_monitor and "13 silent" or "12 silent" })
                hl.exec_cmd("thunderbird", { workspace = "12 silent" })
              end)
            '';
          };

          systemd.user.services = {
            hyprland-workspace-state = lib.mkIf isMultiMonitor {
              Unit = {
                Description = "Preserve Hyprland workspace and monitor layout";
                PartOf = [ "hyprland-session.target" ];
                After = [ "hyprland-session.target" ];
              };
              Service = {
                ExecStart = "${pkgs.bash}/bin/bash ${scriptsDir}/save-workspace.sh";
                Restart = "on-failure";
                Environment = scriptEnvironment;
              };
              Install.WantedBy = [ "hyprland-session.target" ];
            };
            hyprland-portrait-apps = lib.mkIf (portraitMonitor != "") {
              Unit = {
                Description = "Arrange new Discord and Spotify portrait windows";
                PartOf = [ "hyprland-session.target" ];
                After = [ "hyprland-session.target" ];
              };
              Service = {
                ExecStart = "${pkgs.bash}/bin/bash ${scriptsDir}/wait-for-discord-and-move.sh";
                Restart = "on-failure";
                RestartSec = 2;
                Environment = scriptEnvironment;
              };
              Install.WantedBy = [ "hyprland-session.target" ];
            };
            hyprland-resume = {
              Unit = {
                Description = "Restore Hyprland after logind resumes the session";
                PartOf = [ "hyprland-session.target" ];
                After = [ "hyprland-session.target" ];
              };
              Service = {
                ExecStart = "${pkgs.bash}/bin/bash ${scriptsDir}/watch-resume.sh";
                Restart = "on-failure";
                Environment = scriptEnvironment;
              };
              Install.WantedBy = [ "hyprland-session.target" ];
            };
          };

          # --------------------------------------------------------------------------
          # Store-managed compositor helpers
          # --------------------------------------------------------------------------

          xdg.configFile."hypr/xdph.conf".source = ../../../assets/hypr/xdph.conf;
          xdg.configFile."hypr/scripts".source = ../../../assets/hypr/scripts;
        };
    };
}
