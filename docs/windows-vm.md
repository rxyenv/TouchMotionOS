# Test TOMORO on Windows

The `vm` target is a live x86_64 ISO that boots the real launcher, platform
services and catalog directly. It requires no installer or virtual hard disk.
Close the VM, rebuild after source changes, then boot the new ISO.
Data, downloaded games and settings reset on shutdown.
The VM seeds onboarding markers so it opens the home screen immediately.

## Build (WSL2 or a Linux build machine)

Install Nix in your Linux environment. Run from the repository root:

```sh
nix --extra-experimental-features 'nix-command flakes' build \
  path:.#nixosConfigurations.vm.config.system.build.isoImage \
  --out-link result-vm
```

The first build downloads and compiles dependencies, including Flutter; allow
plenty of free disk space. `path:.` includes new untracked source files.
Copy the ISO under `result-vm/iso/` to Windows, for example from WSL:

```sh
mkdir -p /mnt/c/Users/YOUR_NAME/Downloads/TOMORO
cp result-vm/iso/*.iso /mnt/c/Users/YOUR_NAME/Downloads/TOMORO/
```

## Run (Windows PowerShell)

Install [QEMU for Windows](https://www.qemu.org/download/#windows).
Enable **Windows Hypervisor Platform** in Windows Features and restart Windows.
Enable CPU virtualization in firmware if necessary. The script uses QEMU's
[WHPX accelerator](https://www.qemu.org/docs/master/system/whpx.html).

From a Windows checkout of this repository:

```powershell
.\tools\run-vm.ps1 -Iso 'C:\Users\YOUR_NAME\Downloads\TOMORO\touchmotionOS-vm.iso'
```

Use the actual generated ISO filename. Pass `-Qemu 'D:\QEMU\qemu-system-x86_64.exe'`
if QEMU is installed elsewhere. If WHPX cannot start, add `-Accelerator tcg`
for slower software emulation. Defaults are 8 GB RAM and four virtual CPUs;
adjust with `-MemoryMB` and `-CPUs`.

## Debug and limitations

SSH from Windows: `ssh -p 2222 root@127.0.0.1` (password: `tomoro`).
The forwarded port listens only on localhost. If SSH reports a changed host key
after a new boot, remove this VM's old entry with
`ssh-keygen -R '[127.0.0.1]:2222'`.
Inspect `journalctl -u cage-tty1 -u tomoro-store -u tomoro-catalog -b` for UI/service
failures. The guest also has a debug shell on tty2.

The guest uses virtual Ethernet and software graphics. Wi-Fi scanning, camera
pose tracking, Bluetooth pairing, physical device drivers and A/B updates need
hardware testing or separately configured passthrough. The Python pose service
downloads its requirements at boot and needs Internet access; without a camera
its capture may fail. This live ISO does not exercise the appliance installer.
