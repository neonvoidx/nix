{ den, inputs, ... }:
{
  den.aspects.void = { host, ... }: {
    includes = [
      den.aspects.base-system
      den.aspects.gaming
    ];

    nixos =
      {
        lib,
        pkgs,
        ...
      }:
      {
        imports = [ (inputs.self + "/hosts/void/hardware-configuration.nix") ];

        boot = {
          loader.limine = {
            enable = true;
            secureBoot.enable = true;
            style.interface.resolution = lib.mkDefault "3440x1440";
            extraEntries = ''
              /Windows
                  protocol: efi
                  path: boot():/efi/Microsoft/Boot/bootmgfw.efi
            '';
          };
          initrd = {
            enable = true;
            kernelModules = [ "amdgpu" ];
          };
          kernelModules = [
            "amdgpu"
          ];
          kernelParams = [
            # Disables GFXOFF (0x8000) and stutter mode (0x20000); costs ~30W of idle power.
            # "amdgpu.ppfeaturemask=0xfffd7fff"
            "amdgpu.noretry=0"
            "amdgpu.lockup_timeout=10000"
          ];
          blacklistedKernelModules = [
            "snd_hda_intel"
          ];
        };

        hardware = {
          amdgpu = {
            initrd.enable = lib.mkDefault true;
            opencl.enable = true;
            overdrive.enable = true;
            # Keep LACT overdrive support enabled without disabling GFXOFF.
            overdrive.ppfeaturemask = "0xfff7ffff";
          };
          firmware = [ pkgs.linux-firmware ];
          graphics = {
            enable = lib.mkDefault true;
            enable32Bit = lib.mkDefault true;
          };
          steam-hardware.enable = true;
        };

        services = {
          lact = {
            enable = true;
            settings = {
              version = 7;
              daemon = {
                log_level = "info";
                admin_group = "wheel";
                disable_clocks_cleanup = false;
              };
              apply_settings_timer = 5;
              gpus."1002:7550-1EAE:8811-0000:03:00.0" = {
                fan_control_enabled = false;
                pmfw_options = {
                  zero_rpm = true;
                  zero_rpm_threshold = 50;
                };
                power_cap = 289.0;
                performance_level = "auto";
                current_profile = null;
                auto_switch_profiles = false;
              };
            };
          };
          udev.extraRules = ''
            # Via Keyboards
            KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{serial}=="*vial:f64c2b3c*", MODE="0660", GROUP="users", TAG+="uaccess", TAG+="udev-acl"
            # Sat75
            KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{serial}=="*vial:f64c2b3c*", ATTRS{idVendor}=="ca04", ATTRS{idProduct}=="0011", MODE="0660", GROUP="users", TAG+="uaccess", TAG+="udev-acl"
            # Zoom75 Tiga
            KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{serial}=="*vial:f64c2b3c*", ATTRS{idVendor}=="1ea7", ATTRS{idProduct}=="cedd", MODE="0660", GROUP="users", TAG+="uaccess", TAG+="udev-acl"
          '';
        };

        powerManagement.cpuFreqGovernor = "performance";

        environment.variables = {
          AMD_VULKAN_ICD = "RADV";
          MESA_SHADER_CACHE_MAX_SIZE = "32G";
        };

        environment.systemPackages = with pkgs; [
          lact
          sbctl
          amdgpu_top
          pkgsRocm.blender
        ];

        networking = {
          nameservers = host.network.dns;
          networkmanager.enable = false;
          wireless = {
            # Keep the radio available for phone tethering, but keep the known
            # network disabled so wpa_supplicant never auto-associates.
            # Enable it on demand with `wpa_cli enable_network 0`.
            enable = true;
            userControlled = true;
            networks."LittyPitty" = {
              pskRaw = "654787ccc87bf9e3520e3cc82840cf1e3dd182a466e92a70d5f47ecd160501e0";
              extraConfig = "disabled=1";
            };
          };
          interfaces.${host.network.interface} = {
            useDHCP = false;
            ipv4.addresses = [
              {
                address = host.network.ip;
                prefixLength = host.network.prefixLength;
              }
            ];
          };
          defaultGateway = {
            address = host.network.gateway;
            interface = host.network.interface;
            # Higher than the wlan DHCP route metric (1025), so a manually
            # connected hotspot becomes the preferred route only while it is up.
            metric = 2000;
          };
        };

        systemd.network = {
          links."10-${host.network.interface}" = {
            matchConfig.MACAddress = host.network.mac;
            linkConfig.Name = host.network.interface;
          };
          wait-online.anyInterface = true;
        };
      };
  };
}
