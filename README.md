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

## Xbox controller

Plug in the USB receiver and pair the controller using the receiver and
controller sync buttons. Xbox 360 receivers and Xbox One/Series wireless
adapters use different drivers. The appliance enables both.

On the first setup screen, choose **Use a game controller** to continue with
the Xbox controller. Use the D-pad or left stick to move focus, **A** to select,
and **B** to go back or close a dialog. Wi-Fi passwords, timezone search, and
patient PINs have on-screen keys.
