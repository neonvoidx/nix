{
  den.aspects.usb = {
    nixos = {
      services = {
        udisks2.enable = true;
      };
    };
    homeManager = {
      services = {
        udiskie = {
          enable = true;
          automount = true;
          tray = "auto";
        };
      };
    };
  };
}
