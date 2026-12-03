{
  den.aspects.easyeffects.homeManager =
    {
      config,
      ...
    }:
    {
      xdg.configFile = {
        "easyeffects/autoload/easyeffectsrc".source =
          config.lib.file.mkOutOfStoreSymlink "${config.dotfiles.checkoutPath}/assets/easyeffects/autoload/easyeffectsrc";
        "easyeffects/autoload/speexrc".source =
          config.lib.file.mkOutOfStoreSymlink "${config.dotfiles.checkoutPath}/assets/easyeffects/autoload/speexrc";
        "easyeffects/autoload/equalizerrc".source =
          config.lib.file.mkOutOfStoreSymlink "${config.dotfiles.checkoutPath}/assets/easyeffects/autoload/equalizerrc";
      };

      # EasyEffects 8.x uses Qt/KDE config instead of dconf
      # Note: Qt version doesn't have system tray support - feature was removed in Qt port
      # Global settings are written to db/easyeffectsrc on service start.
      services.easyeffects = {
        enable = true;

        # EasyEffects always creates its virtual source; there is no setting
        # to remove it. Keep its input pipeline pointed at a non-existent
        # device so it never captures the mic. The hardware microphone is the
        # default source; keep the input chain disabled so its virtual source
        # cannot be selected by mistake.
        settings = {
          StreamInputs = {
            useDefaultInputDevice = false;
            inputDevice = "ee-input-disabled";
          };
          EffectsPipelines = {
            inputInactivityTimerEnable = true;
            inputInactivityTimeout = 5;
          };
        };

        # NOTE doesn't seem to autoload
        # preset = "headphones";
        extraPresets = {
          # NOTE: Specific EQ for DT1990PRO
          # comment out if you aren't using these or add your own
          # https://autoeq.app/ -> select headphones
          headphones = {
            output = {
              blocklist = [ ];
              "equalizer#0" = {
                input-gain = -4.78;
                num-bands = 10;
                left = {
                  band0 = {
                    frequency = 105.0;
                    gain = 2.5;
                    mode = "BWC (BT)";
                    q = 0.70;
                    type = "Lo-shelf";
                  };
                  band1 = {
                    frequency = 192.1;
                    gain = -4.2;
                    mode = "BWC (BT)";
                    q = 0.83;
                    type = "Bell";
                  };
                  band2 = {
                    frequency = 1217.4;
                    gain = 1.5;
                    mode = "BWC (BT)";
                    q = 1.58;
                    type = "Bell";
                  };
                  band3 = {
                    frequency = 2334.6;
                    gain = 2.2;
                    mode = "BWC (BT)";
                    q = 0.62;
                    type = "Bell";
                  };
                  band4 = {
                    frequency = 3457.5;
                    gain = -2.2;
                    mode = "BWC (BT)";
                    q = 2.22;
                    type = "Bell";
                  };
                  band5 = {
                    frequency = 3818.6;
                    gain = 5.3;
                    mode = "BWC (BT)";
                    q = 1.24;
                    type = "Bell";
                  };
                  band6 = {
                    frequency = 4587.1;
                    gain = 1.5;
                    mode = "BWC (BT)";
                    q = 4.21;
                    type = "Bell";
                  };
                  band7 = {
                    frequency = 5126.7;
                    gain = -5.6;
                    mode = "BWC (BT)";
                    q = 4.17;
                    type = "Bell";
                  };
                  band8 = {
                    frequency = 8507.9;
                    gain = -3.6;
                    mode = "BWC (BT)";
                    q = 3.26;
                    type = "Bell";
                  };
                  band9 = {
                    frequency = 10000.0;
                    gain = -6.6;
                    mode = "BWC (BT)";
                    q = 0.70;
                    type = "Hi-shelf";
                  };
                };
                right = {
                  band0 = {
                    frequency = 105.0;
                    gain = 2.5;
                    mode = "BWC (BT)";
                    q = 0.70;
                    type = "Lo-shelf";
                  };
                  band1 = {
                    frequency = 192.1;
                    gain = -4.2;
                    mode = "BWC (BT)";
                    q = 0.83;
                    type = "Bell";
                  };
                  band2 = {
                    frequency = 1217.4;
                    gain = 1.5;
                    mode = "BWC (BT)";
                    q = 1.58;
                    type = "Bell";
                  };
                  band3 = {
                    frequency = 2334.6;
                    gain = 2.2;
                    mode = "BWC (BT)";
                    q = 0.62;
                    type = "Bell";
                  };
                  band4 = {
                    frequency = 3457.5;
                    gain = -2.2;
                    mode = "BWC (BT)";
                    q = 2.22;
                    type = "Bell";
                  };
                  band5 = {
                    frequency = 3818.6;
                    gain = 5.3;
                    mode = "BWC (BT)";
                    q = 1.24;
                    type = "Bell";
                  };
                  band6 = {
                    frequency = 4587.1;
                    gain = 1.5;
                    mode = "BWC (BT)";
                    q = 4.21;
                    type = "Bell";
                  };
                  band7 = {
                    frequency = 5126.7;
                    gain = -5.6;
                    mode = "BWC (BT)";
                    q = 4.17;
                    type = "Bell";
                  };
                  band8 = {
                    frequency = 8507.9;
                    gain = -3.6;
                    mode = "BWC (BT)";
                    q = 3.26;
                    type = "Bell";
                  };
                  band9 = {
                    frequency = 10000.0;
                    gain = -6.6;
                    mode = "BWC (BT)";
                    q = 0.70;
                    type = "Hi-shelf";
                  };
                };
              };
              plugins_order = [ "equalizer#0" ];
            };
          };
        };
      };
    };
}
