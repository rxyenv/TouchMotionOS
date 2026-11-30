{ pkgs, ... }:

let
  launcher = pkgs.callPackage ../../../launcher { };
  platform = pkgs.callPackage ../../../platform { };
in
{
  # Allow the kiosk user to set the system timezone without a password.
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (action.id === "org.freedesktop.timedate1.set-timezone" &&
          subject.user === "tomoro") {
        return polkit.Result.YES;
      }
    });
  '';
  # iw: tomoro-net shells out to it for the connected SSID.
  # wpa_supplicant: provides wpa_cli, which tomoro-net drives for
  # wifi scan/connect from the settings screen.
  environment.systemPackages = [ launcher platform pkgs.iw pkgs.wpa_supplicant pkgs.steam-run ];

  # The launcher inherits the systemd service PATH, which does not include
  # environment.systemPackages. Make network control and the game runtime available explicitly.
  systemd.services.cage-tty1.path = [ platform pkgs.steam-run ];
  # PAM sessions can leave capabilities on Cage's child processes.
  # Bubblewrap rejects those capabilities before starting steam-run.
  # Cage uses logind for device access and does not need capabilities.
  systemd.services.cage-tty1.serviceConfig = {
    CapabilityBoundingSet = "";
    AmbientCapabilities = "";
  };

  # Wifi managed by wpa_supplicant; userControlled exposes the control
  # socket to the "users" group so the launcher (running as tomoro) can
  # scan and join networks, and lets save_config persist them.
  networking.wireless = {
    enable = true;
    userControlled = true;
    allowAuxiliaryImperativeNetworks = true;
  };

  # Xbox One/Series USB receivers need the xone driver and its firmware.
  # The NixOS module also enables xpad-noone for Xbox 360 receivers.
  hardware.xone.enable = true;
  boot.kernelModules = [ "joydev" ];

  # wlroots (cage) needs a GL/EGL stack; without this it dies on real
  # hardware before the launcher ever starts.
  hardware.graphics.enable = true;

  users.users.tomoro = {
    isNormalUser = true;
    # wpa_supplicant runs as its own user; control sockets in
    # /run/wpa_supplicant are group wpa_supplicant, so the launcher
    # needs membership to scan/join wifi via wpa_cli.
    # input: launcher reads /dev/input/js* devices directly for
    # gamepad navigation (gamepads package).
    extraGroups = [ "wpa_supplicant" "input" ];
  };

  services.cage = {
    enable = true;
    user = "tomoro";
    program = "${launcher}/bin/tomoro_launcher";
  };
}
