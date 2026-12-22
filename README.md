# SysPulse — Automated System Health, Drift & Compliance Reporter

Turns standalone RHCSA exam commands (`find`, `grep`, `cron`, `logger`, `timedatectl`, `tuned-adm`, `systemctl`, `dnf repolist`) into a reusable, scheduled Linux operations tool—with support for **both `cron` and `systemd` timers**.

## PDF Topics Covered
- **Q2 (p.2 & p.9):** Repository availability checks (`dnf`/`yum repolist`)
- **Q3 (p.2):** SELinux mode and custom port policy verification (`http_port_t`)
- **Q4 (p.2–3):** Scheduling with `cron` and writing events via `logger`
- **Q8 (p.5):** NTP sync status (`chronyc tracking`, `timedatectl`)
- **Q9–Q10 (p.5–6):** `find` and `grep` filtering + file redirection
- **Q13 (p.7):** Reusable executable script placed in `/usr/local/bin`
- **Secondary Q3 (p.9):** `tuned` active vs. recommended profile drift check
- **Secondary Q4–Q6 (p.10–11):** Disk, swap, and LVM usage reporting

## Directory Structure
- `scripts/health-report.sh` — Modular Bash health & compliance reporter (gracefully adapts if optional tools aren't present, e.g., when dry-running locally)
- `scripts/verify.sh` — Runs a syntax check and generates a test report into `/tmp`
- `configs/health-report.cron` — Example `/etc/cron.d/rhcsa-health-report` schedule
- `systemd/health-report.service` — `systemd` oneshot unit (modern alternative to cron)
- `systemd/health-report.timer` — Daily `systemd` timer unit

## Installation (on RHEL / Rocky / AlmaLinux)
```bash
sudo install -o root -g root -m 0755 scripts/health-report.sh /usr/local/bin/health-report.sh

# Option A: Classic Cron
sudo install -m 0644 configs/health-report.cron /etc/cron.d/rhcsa-health-report

# Option B: Modern systemd timer (preferred on RHEL 8/9)
sudo install -m 0644 systemd/health-report.service /etc/systemd/system/
sudo install -m 0644 systemd/health-report.timer /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now health-report.timer
systemctl list-timers health-report.timer
```

## EC2 Verification Screenshot
![SysPulse EC2 smoke test output](docs/screenshots/ec2-verify-smoke-test.png)

## Interview Talking Points
1. **`systemd` timers vs. `cron`:**  
   Timers integrate with `journald`, support `Persistent=true` (catch up missed runs after downtime), allow resource/security sandboxing, and are easier to monitor via `systemctl list-timers`.
2. **Why `logger` instead of only redirecting stdout?**  
   Sending summaries to `journald`/syslog via `logger` lets centralized log shippers (rsyslog, Fluentd, Promtail) alert on warnings automatically.
3. **Why `-xdev` with `find` in automated scripts?**  
   Prevents wasting I/O crawling virtual filesystems (`/proc`, `/sys`, `/dev`) or hanging on stale NFS mounts.
