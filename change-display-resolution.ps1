<#
.SYNOPSIS
    Toggles the primary display between 2560x1440 and 1920x1080.
.NOTES
    Right-click > "Run with PowerShell", or use Toggle-Resolution.bat to double-click.
    Edit the values below if you want different resolutions.
#>

$HighWidth = 2560; $HighHeight = 1440
$LowWidth  = 1920; $LowHeight  = 1080

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public class DisplayHelper
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DEVMODE
    {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
        public short dmSpecVersion;
        public short dmDriverVersion;
        public short dmSize;
        public short dmDriverExtra;
        public int dmFields;
        public int dmPositionX;
        public int dmPositionY;
        public int dmDisplayOrientation;
        public int dmDisplayFixedOutput;
        public short dmColor;
        public short dmDuplex;
        public short dmYResolution;
        public short dmTTOption;
        public short dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
        public short dmLogPixels;
        public int dmBitsPerPel;
        public int dmPelsWidth;
        public int dmPelsHeight;
        public int dmDisplayFlags;
        public int dmDisplayFrequency;
        public int dmICMMethod;
        public int dmICMIntent;
        public int dmMediaType;
        public int dmDitherType;
        public int dmReserved1;
        public int dmReserved2;
        public int dmPanningWidth;
        public int dmPanningHeight;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DISPLAY_DEVICE
    {
        public int cb;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]  public string DeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString;
        public int StateFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceID;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern bool EnumDisplayDevices(string lpDevice, uint iDevNum, ref DISPLAY_DEVICE lpDisplayDevice, uint dwFlags);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern bool EnumDisplaySettings(string lpszDeviceName, int iModeNum, ref DEVMODE lpDevMode);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int ChangeDisplaySettingsEx(string lpszDeviceName, ref DEVMODE lpDevMode, IntPtr hwnd, uint dwflags, IntPtr lParam);

    public const int ENUM_CURRENT_SETTINGS = -1;
    public const int DISPLAY_DEVICE_PRIMARY_DEVICE = 0x4;
    public const int DM_PELSWIDTH = 0x80000;
    public const int DM_PELSHEIGHT = 0x100000;
    public const int DM_DISPLAYFREQUENCY = 0x400000;
    public const uint CDS_UPDATEREGISTRY = 0x1;
    public const uint CDS_TEST = 0x2;
    public const int DISP_CHANGE_SUCCESSFUL = 0;

    public static string GetPrimaryDeviceName()
    {
        DISPLAY_DEVICE d = new DISPLAY_DEVICE();
        d.cb = Marshal.SizeOf(d);
        for (uint i = 0; EnumDisplayDevices(null, i, ref d, 0); i++)
        {
            if ((d.StateFlags & DISPLAY_DEVICE_PRIMARY_DEVICE) != 0)
                return d.DeviceName;
            d.cb = Marshal.SizeOf(d);
        }
        return null;
    }

    public static DEVMODE GetCurrent(string device)
    {
        DEVMODE dm = new DEVMODE();
        dm.dmSize = (short)Marshal.SizeOf(dm);
        EnumDisplaySettings(device, ENUM_CURRENT_SETTINGS, ref dm);
        return dm;
    }

    public static int SetResolution(string device, int width, int height)
    {
        DEVMODE dm = GetCurrent(device);
        int freq = dm.dmDisplayFrequency;
        dm.dmPelsWidth = width;
        dm.dmPelsHeight = height;

        // First try keeping the current refresh rate
        dm.dmFields = DM_PELSWIDTH | DM_PELSHEIGHT | DM_DISPLAYFREQUENCY;
        dm.dmDisplayFrequency = freq;
        if (ChangeDisplaySettingsEx(device, ref dm, IntPtr.Zero, CDS_TEST, IntPtr.Zero) != DISP_CHANGE_SUCCESSFUL)
        {
            // Fall back to letting Windows pick the refresh rate
            dm.dmFields = DM_PELSWIDTH | DM_PELSHEIGHT;
        }

        int result = ChangeDisplaySettingsEx(device, ref dm, IntPtr.Zero, CDS_TEST, IntPtr.Zero);
        if (result != DISP_CHANGE_SUCCESSFUL) return result;

        return ChangeDisplaySettingsEx(device, ref dm, IntPtr.Zero, CDS_UPDATEREGISTRY, IntPtr.Zero);
    }
}
'@

$device = [DisplayHelper]::GetPrimaryDeviceName()
if (-not $device) {
    Write-Host "Could not find the primary display." -ForegroundColor Red
    Start-Sleep -Seconds 3
    exit 1
}

$current = [DisplayHelper]::GetCurrent($device)
Write-Host "Primary display ($device): $($current.dmPelsWidth)x$($current.dmPelsHeight) @ $($current.dmDisplayFrequency)Hz"

# If currently at (or above) the high resolution, go low; otherwise go high.
if ($current.dmPelsHeight -ge $HighHeight) {
    $newW = $LowWidth;  $newH = $LowHeight
} else {
    $newW = $HighWidth; $newH = $HighHeight
}

Write-Host "Switching to ${newW}x${newH}..."
$result = [DisplayHelper]::SetResolution($device, $newW, $newH)

if ($result -eq 0) {
    Write-Host "Done." -ForegroundColor Green
} else {
    $reason = switch ($result) {
        1  { "Restart required" }
        -1 { "Failed" }
        -2 { "Mode not supported by this display/driver" }
        -3 { "Bad flags" }
        -5 { "Bad parameter" }
        default { "Error code $result" }
    }
    Write-Host "Could not change resolution: $reason" -ForegroundColor Red
}

Start-Sleep -Seconds 2
