{ lib, modulesPath, ... }:

{
  imports = [
    "${modulesPath}/installer/cd-dvd/installation-cd-minimal.nix"
    ../../modules/kiosk
    ../../modules/system/autologin.nix
    ../../modules/system/debug-ssh.nix
    ../../modules/services/python-server.nix
    ../../modules/services/tomoro-store.nix
  ];

  nixpkgs.config.allowUnfree = true;
  networking.hostName = "tomoro-vm";
  # QEMU supplies Ethernet; Wi-Fi scanning needs a physical adapter.
  networking.wireless.enable = lib.mkForce false;
  hardware.graphics.enable = true;
  # Cage blocks virtual-terminal switching by default. Allow the VM's
  # debug shell on tty2 to be reached with Ctrl+Alt+F2.
  services.cage.extraArguments = [ "-s" ];
  boot.initrd.availableKernelModules = [ "virtio_pci" "virtio_gpu" ];
  # Windows QEMU does not require host OpenGL support with software rendering.
  systemd.services.cage-tty1.environment = {
    WLR_RENDERER = "pixman";
    LIBGL_ALWAYS_SOFTWARE = "1";
    XDG_DATA_HOME = "/home/tomoro/.local/share";
  };

  services.tomoro-server = {
    enable = true;
    dataDir = "/data";
  };
  # Start at the home screen instead of requiring physical remote onboarding.
  systemd.tmpfiles.rules = [
    "d /data 0755 root root -"
    "d /home/tomoro/.local 0755 tomoro users -"
    "d /home/tomoro/.local/share 0755 tomoro users -"
    "d /home/tomoro/.local/share/tomoro 0755 tomoro users -"
    "f /home/tomoro/.local/share/tomoro/initial_setup_done 0644 tomoro users -"
    "f /home/tomoro/.local/share/tomoro/onboarding_done 0644 tomoro users -"
    "f /home/tomoro/.local/share/tomoro/remote_setup_skipped 0644 tomoro users -"
  ];
  networking.firewall.allowedTCPPorts = [ 22 ];
  users.users.root.initialHashedPassword = lib.mkForce null;
  # The debug terminal autologins as tomoro; sudo needs that user's
  # password and wheel membership, rather than the root SSH password.
  users.users.tomoro.initialPassword = "tomoro";
  users.users.tomoro.extraGroups = [ "wheel" ];
  image.baseName = lib.mkForce "touchmotionOS-vm";
  isoImage.squashfsCompression = "zstd -Xcompression-level 6";
  services.getty.helpLine = lib.mkForce "TOMORO VM: launcher on tty1; debug shell on tty2.";
  system.stateVersion = "26.11";
}
