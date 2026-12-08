{ den, ... }:
{
  den.aspects.mpv.homeManager =
    { pkgs, config, ... }:
    let
      colors = config.lib.stylix.colors.withHashtag;
    in
    {
      programs.mpv = {
        enable = true;
        config = {
          gpu-context = "waylandvk";
          vo = "gpu-next";
          gpu-api = "vulkan";
          alang = "en,eng";
          slang = "en,eng";
          subs-with-matching-audio = "no";

          # ModernZ replaces mpv's built-in OSC; the built-in one must be off.
          osc = false;

          # ModernZ docs: keep watch-later from restoring margins that break
          # subtitle/OSD placement once the OSC is shown.
          watch-later-options-remove = [
            "sub-pos"
            "osd-margin-y"
          ];
        };

        scripts = with pkgs.mpvScripts; [
          eisa01.smartskip
          eisa01.smart-copy-paste-2
          eisa01.simplehistory
          eisa01.undoredo
          mpris
          thumbfast
          modernz
        ];

        scriptOpts = {
          # SmartCopyPaste_II defaults to xclip on Linux; use wl-clipboard for Wayland.
          SmartCopyPaste_II = {
            device = "linux";
            linux_copy = "wl-copy";
            linux_paste = "wl-paste";
          };

          # SmartSkip defines "prologue" (^Intro/Prologue) but doesn't auto-skip it by default.
          SmartSkip = {
            skip = ''[ ["internal-chapters", "toggle;toggle_idx;prologue;opening;ending;preview"], ["external-chapters", "toggle;toggle_idx"] ]'';
          };

          modernz = {
            layout = "default";
            icon_theme = "fluent";
            icon_style = "mixed";
            font = config.stylix.fonts.sansSerif.name;

            # Accents Stylix leaves at ModernZ defaults, mapped to Eldritch.
            osc_color = colors.base00;
            seek_handle_color = colors.base0E;
            seek_handle_border_color = colors.base0D;
            nibble_color = colors.base0D;
            nibble_current_color = colors.base05;
            ab_loop_color = colors.base0E;
            held_element_color = colors.base04;
            thumbnail_box_color = colors.base01;
            thumbnail_box_outline = colors.base02;
            windowcontrols_close_hover = colors.base08;
            windowcontrols_max_hover = colors.base0A;
            windowcontrols_min_hover = colors.base0B;
          };

          thumbfast = {
            network = true;
          };
        };
      };
    };
}
