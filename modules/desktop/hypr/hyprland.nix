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
          # Build against the same Hyprland headers and ABI as the NixOS session.
          scrolloverview = pkgs.hyprlandPlugins.mkHyprlandPlugin (finalAttrs: {
            pluginName = "scrolloverview";
            version = inputs.scrolloverview.shortRev;
            src = inputs.scrolloverview;
            dontUseCmakeConfigure = true;
            SCROLLOVERVIEW_BUILD_VERSION = finalAttrs.version;
            installPhase = ''
              runHook preInstall
              install -Dm755 scrolloverview.so "$out/lib/libscrolloverview.so"
              runHook postInstall
            '';
            meta.description = "Scrollable workspace overview for Hyprland";
          });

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
            plugins = [ scrolloverview ];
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

              -- Reserve the original monitor defaults for startup and resume. Other
              -- slots are created on demand by Hyprland's monitor-relative selectors.
              if multi_monitor then
                hl.workspace_rule({ workspace = "1", monitor = default_monitor, default = true })
                hl.workspace_rule({ workspace = "2", monitor = secondary_monitor, default = true })
                for id = 3, 12 do
                  hl.workspace_rule({ workspace = tostring(id), monitor = default_monitor })
                end
              end
              if portrait_monitor ~= "" then
                hl.workspace_rule({ workspace = "13", default_name = "d", monitor = portrait_monitor, default = true })
                hl.workspace_rule({ workspace = "m[" .. portrait_monitor .. "]", layout_opts = { direction = "down" } })
              end

              -- Toggle first so an empty pad is visible when its client maps. Startup
              -- and background windows use silent rules and never toggle a pad open.
              local function toggle_pad(name)
                hl.dispatch(hl.dsp.workspace.toggle_special(name))
                local pad = hl.get_active_special_workspace()
                if pad and pad.addressable_name == "special:" .. name and pad.is_empty then
                  hl.exec_cmd(name)
                end
              end

              local app_actions = {
                s = function() toggle_pad("steam") end,
                t = function() toggle_pad("thunderbird") end,
                g = hl.dsp.exec_cmd("${config.home.homeDirectory}/scripts/focus-app.sh game"),
                d = hl.dsp.exec_cmd("${config.home.homeDirectory}/scripts/focus-app.sh app discord '^Discord Popout$'"),
              }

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
              hl.bind(mod .. " + f", hl.dsp.layout("colresize 1.0"), { description = "Full column width" })
              hl.bind(mod .. " + SHIFT + f", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }), { description = "Toggle fullscreen" })
              hl.bind(mod .. " + c", hl.dsp.layout("center"), { description = "Center column" })
              hl.bind("ALT + TAB", hl.dsp.exec_cmd("noctalia msg window-switcher hold"), { description = "Window switcher" })

              -- -----------------------------------------------------------------------
              -- 3. Workspace Overview
              -- -----------------------------------------------------------------------

              hl.config({
                plugin = {
                  scrolloverview = {
                    -- Stack workspaces across the scrolling axis. Rotated outputs
                    -- show workspaces side by side, preserving their vertical rows.
                    layout = "auto",
                    workspace_gap = 12,
                  },
                },
              })

              local function toggle_overview()
                hl.plugin.scrolloverview.overview("toggle all")
              end
              hl.bind(mod .. " + TAB", toggle_overview, { description = "Workspace overview" })

              hl.define_submap("scrolloverview", function()
                local function close_overview()
                  hl.plugin.scrolloverview.overview("off")
                end
                local function confirm_selection()
                  hl.plugin.scrolloverview.overview("select")
                  hl.plugin.scrolloverview.window("select")
                  close_overview()
                end
                hl.bind(mod .. " + TAB", toggle_overview, { description = "Workspace overview" })
                hl.bind("escape", close_overview, { description = "Close workspace overview" })
                hl.bind("return", confirm_selection, { description = "Confirm overview selection" })
                hl.bind("mouse:272", confirm_selection, { mouse = true })

                -- Absolute workspace IDs can also reach the other outputs.
                for workspace = 1, 10 do
                  hl.bind(tostring(workspace % 10), function()
                    close_overview()
                    hl.dispatch(hl.dsp.focus({ workspace = tostring(workspace) }))
                  end, { description = "Select workspace " .. workspace })
                end
                for key, action in pairs(app_actions) do
                  hl.bind(key, function()
                    close_overview()
                    hl.dispatch(action)
                  end)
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
                    hl.plugin.scrolloverview.navigate(direction)
                  end, { repeating = true, description = "Focus overview " .. direction })
                end
              end)

              -- -----------------------------------------------------------------------
              -- 4. Focus And Layout
              -- -----------------------------------------------------------------------

              -- Count distinct columns on the requested side, including offscreen
              -- ones. On portrait outputs the primary axis is vertical.
              local function columns_to_edge(window, first)
                local axis = window.monitor.name == portrait_monitor and "y" or "x"
                local origin = window.at[axis]
                local edge, count, seen = window, 0, {}
                for _, other in ipairs(window.workspace:get_windows()) do
                  if other.mapped and not other.hidden and not other.floating then
                    local pos = other.at[axis]
                    local on_side = (first and pos < origin) or (not first and pos > origin)
                    if on_side and not seen[pos] then
                      seen[pos] = true
                      count = count + 1
                      if (first and pos < edge.at[axis]) or (not first and pos > edge.at[axis]) then
                        edge = other
                      end
                    end
                  end
                end
                return count, edge
              end

              local function column_edge(first, move)
                local w = hl.get_active_window()
                if not w or w.floating then return end
                local count, edge = columns_to_edge(w, first)
                if move then
                  for _ = 1, count do
                    hl.dispatch(hl.dsp.layout(first and "swapcol l" or "swapcol r"))
                  end
                else
                  hl.dispatch(hl.dsp.focus({ window = edge }))
                end
              end

              -- Hyprland's directional move merges adjacent columns. Swap columns
              -- along the scrolling axis and reserve merging for Ctrl+H/L.
              local function move_direction(direction)
                local w = hl.get_active_window()
                if not w then return end
                local vertical = w.monitor.name == portrait_monitor
                if not w.floating and vertical == (direction == "up" or direction == "down") then
                  local first = direction == "left" or direction == "up"
                  if columns_to_edge(w, first) > 0 then
                    hl.dispatch(hl.dsp.layout(first and "swapcol l" or "swapcol r"))
                    return
                  end
                end
                hl.dispatch(hl.dsp.window.move({ direction = direction }))
              end

              for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
                local monitor = direction:sub(1, 1)
                local arrow = direction:gsub("^.", string.upper)
                hl.bind(mod .. " + " .. key, hl.dsp.focus({ direction = direction }), { description = "Focus window " .. direction, repeating = true })
                hl.bind(mod .. " + SHIFT + " .. key, function() move_direction(direction) end, { description = "Move window " .. direction, repeating = true })
                for _, shortcut in ipairs({ arrow, "ALT + " .. key }) do
                  hl.bind(mod .. " + " .. shortcut, hl.dsp.focus({ monitor = monitor }), { description = "Focus monitor " .. direction, repeating = true })
                end
                hl.bind(mod .. " + SHIFT + " .. arrow, hl.dsp.window.move({ monitor = monitor }), { description = "Move to monitor " .. direction, repeating = true })
              end

              for key, first in pairs({ BackSpace = true, a = false }) do
                local label = first and "first" or "last"
                hl.bind(mod .. " + " .. key, function() column_edge(first, false) end, { description = "Focus " .. label .. " column" })
                hl.bind(mod .. " + SHIFT + " .. key, function() column_edge(first, true) end, { description = "Move column to " .. label })
              end

              hl.bind(mod .. " + CTRL + h", hl.dsp.layout("consume_or_expel prev"), { description = "Join or split left", repeating = true })
              hl.bind(mod .. " + CTRL + l", hl.dsp.layout("consume_or_expel next"), { description = "Join or split right", repeating = true })
              hl.bind(mod .. " + p", function()
                local w = hl.get_active_window()
                if not w then return end
                if not w.floating then hl.dispatch(hl.dsp.window.float({ action = "set" })) end
                hl.dispatch(hl.dsp.window.pin({ action = "toggle" }))
              end, { description = "Toggle pinned" })
              hl.bind(mod .. " + r", hl.dsp.layout("colresize +conf"), { description = "Next column size" })
              hl.bind(mod .. " + SHIFT + r", hl.dsp.layout("colresize -conf"), { description = "Previous column size" })
              hl.bind(mod .. " + equal", hl.dsp.layout("colresize +0.05"), { description = "Grow column", repeating = true })
              hl.bind(mod .. " + minus", hl.dsp.layout("colresize -0.05"), { description = "Shrink column", repeating = true })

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

              for index = 1, 10 do
                local key = tostring(index % 10)
                local workspace = "r~" .. index
                hl.bind(mod .. " + " .. key, hl.dsp.focus({ workspace = workspace }), { description = "Focus local workspace " .. index })
                hl.bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = workspace }), { description = "Move to local workspace " .. index })
              end
              hl.bind(mod .. " + d", app_actions.d, { description = "Focus Discord" })
              hl.bind(mod .. " + g", app_actions.g, { description = "Focus game" })
              hl.bind(mod .. " + s", app_actions.s, { description = "Toggle Steam" })
              hl.bind(mod .. " + t", app_actions.t, { description = "Toggle Thunderbird" })
              hl.bind(mod .. " + grave", hl.dsp.focus({ workspace = "previous_per_monitor" }), { description = "Last workspace" })

              for key, previous in pairs({ Home = true, End = false }) do
                local workspace = previous and "r-1" or "r+1"
                local label = previous and "previous" or "next"
                hl.bind(mod .. " + " .. key, hl.dsp.focus({ workspace = workspace }), { description = "Focus " .. label .. " workspace", repeating = true })
                hl.bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = workspace }), { description = "Move to " .. label .. " workspace", repeating = true })

                local wheel = previous and "mouse_up" or "mouse_down"
                local side = previous and "left" or "right"
                hl.bind(mod .. " + " .. wheel, hl.dsp.layout("focus " .. side), { description = "Focus window " .. side })
                hl.bind(mod .. " + mouse_" .. side, hl.dsp.focus({ direction = side }), { description = "Focus window or output " .. side })
                hl.bind(mod .. " + CTRL + " .. wheel, function()
                  local before = hl.get_active_window()
                  if before then hl.dispatch(hl.dsp.layout(previous and "focus up" or "focus down")) end
                  local after = hl.get_active_window()
                  if not before or not after or before.address == after.address then
                    hl.dispatch(hl.dsp.focus({ workspace = workspace }))
                  end
                end, { description = "Focus window or " .. label .. " workspace" })
              end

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
              -- Target the current regular workspace even when launching from Steam's pad.
              local game_rule = rule_with_defaults({
                workspace = "r+0",
                fullscreen = true,
                content = "game",
                render_unfocused = true,
              })
              local battlenet_rule = rule_with_defaults({
                float = false,
                fullscreen = false,
                fullscreen_state = "0 0",
                workspace = "r+0 silent",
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
              hl.window_rule({ name = "luciole", match = { class = "^dev[.]noctalia[.]luciole$" }, scrolling_width = 0.5 })

              local thunderbird = "^(thunderbird|org[.]mozilla[.]Thunderbird)$"
              hl.window_rule({
                name = "thunderbird",
                match = { class = thunderbird, title = "negative:.*Reminder.*" },
                workspace = "special:thunderbird silent",
                suppress_event = "activatefocus",
              })
              hl.window_rule({
                name = "thunderbird-compose",
                match = { class = thunderbird, title = ".* - Thunderbird$" },
                float = false,
              })

              hl.window_rule({
                name = "xwaylandhelper",
                match = { xwayland = true, title = "^$", class = "^$", initial_class = "^$", initial_title = "^$" },
                opacity = "0.0",
                float = true,
                no_blur = true,
                suppress_event = "activatefocus",
              })
              if portrait_monitor ~= "" then
                -- In a down-scrolling workspace scrolling_width is a fraction of height.
                local discord = "^(discord|com[.]discord[.]libdiscord)$"
                hl.window_rule({
                  name = "discord",
                  match = { class = discord, initial_title = "negative:Discord Popout" },
                  workspace = "13 silent",
                  scrolling_width = 0.75,
                })
                hl.window_rule({
                  name = "discord-popout",
                  match = { class = discord, initial_title = "Discord Popout" },
                  workspace = "2 silent",
                })
                hl.window_rule({
                  name = "spotify",
                  match = { class = "spotify" },
                  workspace = "13 silent",
                  scrolling_width = 0.25,
                })
              end
              hl.window_rule({
                name = "streamcontroller",
                match = { class = "com.core447.StreamController" },
                workspace = "special:streamcontroller silent",
              })

              hl.window_rule({ name = "godot_all", match = { class = "Godot" }, workspace = "6", float = true })
              floating_rule("godot_game", { title = ".*(DEBUG).*", initial_title = "Godot" }, {
                workspace = "r+0",
                content = "game",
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
                workspace = "r+0",
                render_unfocused = true,
                confine_pointer = true,
                fullscreen = true,
                no_blur = true,
                no_shadow = true,
                no_glow=true;
                no_wobble=true;
              })
              local steam = "^(steam|Steam)$"
              -- Let Hyprland float Steam's menus and tooltips at their requested positions.
              hl.window_rule({
                name = "steam",
                match = { class = steam, title = "negative:^notificationtoasts.*" },
                workspace = "special:steam silent",
                suppress_event = "activatefocus",
              })
              hl.window_rule({
                name = "steampopup",
                match = { title = "Steamwebhelper" },
                workspace = "special:steam silent",
                suppress_event = "activatefocus",
              })
              floating_rule("steam-dialog", { class = steam, initial_title = "^(Special Offers|Sign in( to Steam)?)$" }, {
                center = true,
                pin = false,
              })
              -- r+0 is the current ordinary workspace even while a pad is open.
              hl.window_rule({
                name = "steamnotification",
                match = { class = steam, title = "^notificationtoasts.*" },
                workspace = "r+0 silent",
                pin = true,
                no_initial_focus = true,
                suppress_event = "activatefocus",
                float = true,
              })

              game_rule("steamgames", { class = "^steam_app_.*$" })
              floating_rule("lostarksplash", { class = "^steam_app_.*$", initial_title = "SplashScreen" }, {
                center = true,
                fullscreen = false,
                render_unfocused = false,
              })
              game_rule("proton-game", { xdg_tag = "^proton-game$" })
              game_rule("ffxiv", { title = "FINAL FANTASY XIV" }, {
                float = false,
              })
              game_rule("gamescopegames", { class = "gamescope" })
              local function wow_rule(name, match)
                game_rule(name, match, {
                  suppress_event = "fullscreen",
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
              game_rule("ow", { class = "overwatch.exe", initial_title = "Overwatch" })
              game_rule("hytale", { title = "Hytale", class = "HytaleClient" })

              battlenet_rule("battlenetxwayland", { title = "^Battle.net.*" })
              hl.window_rule({
                name = "bnetgifts",
                match = { class = "steam_app_0", title = "Gifts" },
                render_unfocused = false,
                float = true,
                fullscreen = false,
                fullscreen_state = "0 0",
                workspace = "r+0",
                suppress_event = "fullscreen",
              })
              hl.window_rule({
                name = "bnetwhispers",
                match = { title = "Battle.net.*Chats and Groups" },
                render_unfocused = false,
                float = true,
                fullscreen = false,
                fullscreen_state = "0 0",
                workspace = "r+0",
                suppress_event = "fullscreen",
              })
              hl.window_rule({
                name = "bnettrayiconwindow",
                match = { initial_class = "explorer.exe" },
                float = true,
                size = { "25", "25" },
                move = reminder_move,
                fullscreen = false,
                workspace = "r+0 silent",
                suppress_event = "fullscreen activatefocus",
              })
              battlenet_rule("battlenet", { initial_class = "battle.net.exe" })
              hl.window_rule({
                name = "bnetsettings",
                match = { title = "Battle.net Settings", class = "steam_app_.*" },
                render_unfocused = false,
                pin = true,
              })

              floating_rule("thunderbird-reminder", { class = thunderbird, title = ".*Reminder.*" }, {
                workspace = portrait_monitor ~= "" and "13 silent" or "r+0 silent",
                no_initial_focus = true,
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
                  gaps_in = 4,
                  gaps_out = 8,
                  border_size = 3,
                  resize_on_border = true,
                  layout = "scrolling",
                  no_focus_fallback = true,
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

                scrolling = {
                  column_width = 0.9,
                  explicit_column_widths = "0.5, 0.9",
                  fullscreen_on_one_column = false,
                  -- Fit the hovered column even when only a sliver is visible.
                  follow_focus = 1,
                  follow_min_visible = 0.0,
                  focus_fit_method = 1,
                  wrap_focus = false,
                  wrap_swapcol = false,
                },

                binds = {
                  hide_special_on_workspace_change = false,
                  scroll_event_delay = 150,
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
              hl.on("window.open", float_bitwarden_popup)

              hl.on("monitor.added", function()
                if not multi_monitor then return end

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
                hl.exec_cmd("firefox", multi_monitor and { workspace = "2 silent" } or {})
                hl.exec_cmd("spotify", portrait_monitor ~= "" and { workspace = "13 silent" } or {})
                hl.exec_cmd("thunderbird")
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
