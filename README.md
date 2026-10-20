# TouchMotionOS

Build and export the bootable appliance installer from WSL/Linux:

```sh
bash tools/build-installer.sh '/mnt/d/TouchMotion ISOs'
```

This builds the `iso` target with the appliance system included. Each exported
file is named `TouchMotionOS-installer-x86_64-<UTC timestamp>-<SHA256 prefix>.iso`,
with a matching `.iso.sha256` file. Previous builds are never overwritten.
Boot the USB installer and run `tomoro-install` to install the appliance.

For development on Windows, use the [live VM build](docs/windows-vm.md).
