# Process Monitor Script

Bash watchdog script that continuously monitors running processes, alerts on high CPU or memory usage, automatically restarts dead services via systemctl, and sends email notifications — with full logging and a built-in report generator.

## Features

- Monitors one or more processes simultaneously, passed as arguments.
- Detects when a process is dead and immediately attempts an automatic restart via `systemctl`.
- Verifies the process is actually alive after restarting — doesn't just trust systemctl's exit code.
- Tracks total CPU and memory usage across all PIDs belonging to a process (handles multi-worker services like nginx correctly).
- Raises a warning when CPU or memory exceeds configurable thresholds.
- Sends an email alert whenever a process is restarted (requires `mail` utility to be configured).
- Generates a full incident report from the log file using the `--report` flag.
- Logs every check, alert, action, and error with a timestamp to a log file.
- Prints a runtime summary on exit when you press `Ctrl+C`.

## Usage

```bash
chmod +x monitor.sh
sudo ./monitor.sh <process1> [process2] [process3] ...
```

**Examples:**

```bash
# Monitor a single process
sudo ./monitor.sh nginx

# Monitor multiple processes at once
sudo ./monitor.sh nginx mysql apache2

# Generate a report from existing log history
sudo ./monitor.sh --report
```

**Example output:**

```
[2025-06-01 14:00:05] [INFO] Starting Watchdog for: nginx mysql
[2025-06-01 14:00:05] [INFO] Settings: Interval=5s | CPU Limit=80% | Mem Limit=80%
[2025-06-01 14:00:10] [ALERT] Process 'nginx' is NOT running!
[2025-06-01 14:00:10] [ACTION] Attempting to restart 'nginx' via systemctl...
[2025-06-01 14:00:12] [INFO] Successfully restarted 'nginx'.
[2025-06-01 14:00:12] [INFO] Email alert successfully sent to admin@example.com
```

**Report output:**

```
==================================================
             PROCESS MONITOR REPORT
==================================================
Log File Analyzed: /var/log/process_monitor_script.log
Since: 2025-06-01 14:00:05
--------------------------------------------------
Total Alerts (Process Dead): 3
Total Warnings (Resource Spikes): 7
Total Restart Actions Taken: 3
Total Failed Restarts: 1
--------------------------------------------------
Recent Incident Log History (Last 10 Critical Events):
...
==================================================
```

## Configuration

At the top of the script you can adjust these variables:

| Variable | Default | Description |
|---|---|---|
| `CHECK_INTERVAL` | `5` | Seconds between each check cycle |
| `CPU_THRESHOLD` | `80` | Alert when CPU usage exceeds this percentage |
| `MEM_THRESHOLD` | `80` | Alert when memory usage exceeds this percentage |
| `LOG_FILE` | `/var/log/process_monitor_script.log` | Where to write logs |
| `ALERT_EMAIL` | `your_email@example.com` | Email address for restart notifications |

## Requirements

- Linux OS
- Root privileges (run with `sudo`)
- `systemctl` — for restarting services (pre-installed on most Linux distros)
- `mail` utility — only needed for email alerts (optional)

```bash
# Install mail utility if needed
sudo apt install mailutils
```

## Author

Ahmed M Miqdad — [github.com/ahmed-m-miqdad](https://github.com/ahmed-m-miqdad)