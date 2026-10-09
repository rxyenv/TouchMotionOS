param(
    [Parameter(Mandatory = $true)][string]$Iso,
    [string]$Qemu = "C:\Program Files\qemu\qemu-system-x86_64.exe",
    [ValidateSet("whpx", "tcg")][string]$Accelerator = "whpx",
    [ValidateRange(2048, 65536)][int]$MemoryMB = 8192,
    [ValidateRange(1, 32)][int]$CPUs = 4
)

$ErrorActionPreference = "Stop"
if (-not (Test-Path -LiteralPath $Qemu -PathType Leaf)) {
    throw "QEMU executable missing: $Qemu. Install QEMU or pass -Qemu with its path."
}
$isoPath = (Resolve-Path -LiteralPath $Iso).Path
$qemuArgs = @(
    "-name", "TOMORO development VM",
    "-machine", "q35",
    "-accel", $Accelerator,
    "-m", "$MemoryMB",
    "-smp", "$CPUs",
    "-vga", "virtio",
    "-device", "qemu-xhci",
    "-device", "usb-tablet",
    "-nic", "user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22",
    "-boot", "d",
    "-cdrom", $isoPath
)
& $Qemu @qemuArgs
if ($LASTEXITCODE -ne 0) {
    throw "QEMU exited with code $LASTEXITCODE. If WHPX is unavailable, try -Accelerator tcg."
}
