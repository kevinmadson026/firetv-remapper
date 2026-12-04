# Fire TV Remote Button Remapper

A lightweight utility for remapping dedicated application buttons—or any other button—on an Amazon Fire TV Stick remote to launch applications of your choice.

<img width="224" height="365" alt="Fire TV Remote" src="https://github.com/user-attachments/assets/377983f0-aa08-4f6e-b8de-720c8664aa5a" />

## Features

- **Fully customizable:** Change the application launched by each button or capture new button event codes to remap other buttons.

- **Sleep-aware monitoring:** Event capture is paused while the Fire TV is asleep and resumes after wake-up. The remote state is written as `SLEEPING`, and the watchdog does not treat that state as a service failure.

- **Default mappings:**
  - Prime Video opens YouTube (`com.google.android.youtube.tv` ).
  - Netflix opens Kodi (`org.xbmc.kodi`).
  - Disney opens VLC (`org.videolan.vlc`).
  - Hulu opens Downloader (`com.esaba.downloader`).
  - TV button open Recent Apps

- ** (Optional) Keep-alive manager:** A background monitor running on the host computer keeps key interception active.

## How It Works

> This script runs on your computer, which communicates with the Fire TV through ADB.

Amazon Fire OS may terminate background processes running locally on the TV. For this reason, `run.bat` runs on the host computer and performs the following tasks:

1. Maintains an active ADB connection to capture remote-control keypresses in real time.

1. Performs health checks and automatically restarts the monitoring loop every three minutes to prevent timeouts from interrupting the listener.

1. Intercepts the original application launch, closes the default application, and opens the application configured for that button.

Your computer must remain powered on and connected to the same local network as the Fire TV for the remapping service to remain active.

## Prerequisites

Before running the script, make sure that:

1. Your computer and Fire TV Stick are connected to the same local Wi-Fi network.

1. ADB debugging is enabled on the Fire TV Stick.

1. ADB is installed and available in your computer's terminal or Command Prompt.

1. The repository's `.gitattributes` file is configured to preserve Unix-style LF line endings for shell scripts.

1. Your Fire TV IP address is correct and the Fire TV is authorized for ADB connections.

If your router assigns IP addresses automatically, consider creating a DHCP reservation for the Fire TV. Otherwise, its IP address may change and you may need to update `run.bat` or `run_linux.sh`.

Before starting the launcher, verify the ADB connection:

```bash
adb connect YOUR_FIRE_TV_IP:5555
adb devices
```

The Fire TV should appear with the status `device`. If the status is `unauthorized`, approve the **Allow USB debugging?** dialog on the Fire TV. If it is `offline`, confirm that both devices are on the same network and reconnect with `adb disconnect YOUR_FIRE_TV_IP:5555` followed by `adb connect YOUR_FIRE_TV_IP:5555`.

## Optional: Capture Button Event Codes

If your remote-control model uses a different button layout, you can capture the button codes manually:

```bash
adb -s YOUR_FIRE_TV_IP:5555 shell "getevent"
```

Press the dedicated application buttons on the remote and observe the terminal output. Then update the target event codes in `firetv-remapper.sh`:

```bash
TARGET_EVENT_PRIMEVIDEO="02e9"
TARGET_EVENT_NETFLIX="02e8"
TARGET_EVENT_DISNEY="02ea"
TARGET_EVENT_HULU="02eb"
```

## Step 1: Enable ADB Debugging on Fire TV

### Enable Developer Options

1. Go to **Settings > My Fire TV > About**.

1. Highlight your device name and press the Select button seven times rapidly, until Fire TV confirms that developer options are enabled.

### Turn on ADB Debugging

1. Return to **My Fire TV > Developer Options**.

1. Set **ADB Debugging** to **On**.

### Find the Fire TV IP Address

1. Go to **Settings > My Fire TV > About > Network**.

1. Note the displayed IP address, such as `192.168.1.7`.

## Find Application Package Names

To remap a button to another application, you need its exact Android package name, such as `org.smarttube.stable`.

### Method 1: Using ADB

This is the fastest method:

```bash
# Connect to your Fire TV
adb connect YOUR_FIRE_TV_IP:5555

# Linux, macOS, Git Bash, or WSL
adb shell pm list packages | grep -i "youtube"
```

On Windows Command Prompt, use `findstr` instead:

```
adb shell pm list packages | findstr /I youtube
```

### Method 2: Using a Web Browser

Find the application's page on the Google Play Store or APKMirror and look for the `id` parameter in the URL.

For example:

```
https://play.google.com/store/apps/details?id=com.spotify.tv.android
```

The package name in this example is `com.spotify.tv.android`.

### Method 3: Using a Fire TV Application

You can install applications such as **Background Apps and Processes** or **App Inspector** directly on your Fire TV to inspect package names.

## Configuration and Setup

### 1. Set the Fire TV IP Address

Open `run.bat` on Windows or `run_linux.sh` on Linux in a text editor, and update the `IP_ADDRESS` variable:

```
set IP_ADDRESS=192.168.1.7:5555
```

For `run_linux.sh`, update the corresponding variable using this format:

```bash
IP_ADDRESS="192.168.1.7:5555"
```

### 2. Customize Applications

To change the applications launched by the buttons, open `firetv-remapper.sh` and update the target package names:

```bash
APP01_PACKAGE="com.google.android.youtube.tv" # Prime Video button
APP02_PACKAGE="org.xbmc.kodi"                  # Netflix button
APP03_PACKAGE="org.videolan.vlc"               # Disney+ button
APP04_PACKAGE="com.esaba.downloader"           # Hulu button
```

## Running the Remapper

### Sleep/standby behavior

When `dumpsys power` reports that the Fire TV is asleep, `firetv-remapper.sh` does not run `getevent` or process button events. It waits and resumes automatically after the device wakes. You can inspect the state with:

```bash
adb -s YOUR_FIRE_TV_IP:5555 shell "cat /sdcard/firetv-remapper.state"
```

The expected values are `MONITORING` while active and `SLEEPING` while paused.

The message `Ignoring PRIMEVIDEO press while another button handler is active` is not present in this package. It was an unnecessary message from a different/local version that attempted to handle events concurrently; event handling here remains sequential.

On Windows, `run.bat` automatically uploads the current `firetv-remapper.sh` file to the Fire TV, normalizes its line endings, grants execution permission, creates the log file, and starts the service. No manual file transfer or remote file preparation is required.

1. Make sure the Fire TV is turned on and connected to your Wi-Fi network.

1. Confirm that the `IP_ADDRESS` variable in the launcher is correct.

1. Launch `run.bat` on Windows or `run_linux.sh` on Linux.

1. If the Fire TV displays an **Allow USB debugging?** dialog, select **Always allow from this computer** and then choose **OK**.

1. Keep the Command Prompt or terminal window open. The host script maintains the connection and automatically restarts the monitoring loop every three minutes to prevent the listener from being terminated. Closing the launcher window stops the host-side watchdog, so button remapping may stop working.

After starting the service, you can confirm that only one listener is active with:

```bash
adb -s YOUR_FIRE_TV_IP:5555 shell "ps | grep '[g]etevent'"
```

On Windows Command Prompt, you can use:

```
adb -s YOUR_FIRE_TV_IP:5555 shell "ps | findstr /I getevent"
```

On a normal installation, this should show one `getevent` process. If you restart the launcher, wait a few seconds and run the check again to ensure that an old listener was not left behind.

## Troubleshooting

### The script fails with a syntax or interpreter error

The Windows launcher automatically normalizes the shell script's line endings before starting it. If the error persists, confirm that the repository's `.gitattributes` configuration preserves LF line endings for shell scripts and restart `run.bat`.

### Permission denied when starting the script

`run.bat` automatically grants execution permission to the remote script each time it starts. Restart the launcher after confirming that the Fire TV is connected and authorized for ADB.

### `WARNING: Log stream interrupted` appears repeatedly

`run.bat` automatically creates the remote log file before starting the service. Confirm that the Fire TV is online, that the configured IP address is correct, and that the log monitor is using the same device address as the main launcher.

### The Fire TV cannot be found after it was working previously

The router may have assigned a new IP address to the Fire TV. Find the current address under **Settings > My Fire TV > About > Network**, update `IP_ADDRESS` in the appropriate launcher, and reconnect:

```bash
adb disconnect YOUR_FIRE_TV_IP:5555
adb connect CURRENT_FIRE_TV_IP:5555
```

To avoid this issue, configure a DHCP reservation for the Fire TV in your router.

### The launcher reports that the local script is missing

Make sure that `firetv-remapper.sh` is in the same folder as `run.bat` before starting the launcher.
