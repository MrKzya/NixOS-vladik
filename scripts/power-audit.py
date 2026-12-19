#!/usr/bin/env python3
"""Read Linux power counters. Emit JSON without changing power policy."""
import argparse
import json
import os
import re
import subprocess
import time
from datetime import datetime, timezone
from pathlib import Path


def read(path):
    try:
        return Path(path).read_text().strip()
    except OSError:
        return ""


def number(path):
    try:
        return int(read(path))
    except ValueError:
        return None


def command(*args):
    try:
        return subprocess.check_output(args, stderr=subprocess.DEVNULL, text=True, timeout=5).strip()
    except (OSError, subprocess.SubprocessError):
        return ""


def battery(device):
    def value(key):
        return number(device / key)

    energy, power = value("energy_now"), value("power_now")
    source = "energy_now"
    if energy is None:
        charge, voltage = value("charge_now"), value("voltage_min_design")
        if charge is not None and voltage:
            energy = charge * voltage / 1e6
        source = "charge_now * design_voltage"
    if power is None:
        current, voltage = value("current_now"), value("voltage_now")
        if current is not None and voltage:
            power = current * voltage / 1e6
    return dict(name=device.name, status=read(device / "status"), percent=value("capacity"),
                wh=None if energy is None else energy / 1e6, source=source,
                watts=None if power is None else abs(power) / 1e6)


def process_ticks():
    ticks = {}
    for path in Path("/proc").glob("[0-9]*/stat"):
        try:
            name, _, fields = path.read_text(errors="replace").rpartition(") ")
        except OSError:
            continue
        data = fields.split()
        if len(data) >= 20:
            # PID and starttime distinguish recycled PIDs. Never read command lines.
            ticks[(path.parent.name, data[19])] = (name.partition("(")[2], int(data[11]) + int(data[12]))
    return ticks


def busiest(before, after, elapsed, hz):
    totals = {}
    for key in before.keys() & after.keys():
        name, ticks = after[key]
        delta = ticks - before[key][1]
        if delta > 0:
            totals[name] = totals.get(name, 0) + delta
    return {name: round(100 * totals[name] / (elapsed * hz), 2)
            for name in sorted(totals, key=totals.get, reverse=True)[:10]}


def sample():
    supplies = sorted(Path("/sys/class/power_supply").glob("*"))
    cpu = Path("/sys/devices/system/cpu")
    policy = cpu / "cpufreq/policy0"
    stats = read("/proc/stat").splitlines()
    ticks = list(map(int, stats[0].split()[1:9]))
    counters = {k: int(v[0]) for k, *v in map(str.split, stats) if k in ("intr", "ctxt")}
    pm = Path("/sys/power/suspend_stats")
    pci = sorted(Path("/sys/bus/pci/devices").glob("*"))
    return dict(
        time=datetime.now(timezone.utc).isoformat(), boot=read("/proc/sys/kernel/random/boot_id"),
        elapsed=time.clock_gettime(time.CLOCK_BOOTTIME), awake=time.monotonic(),
        kernel=os.uname().release, system=os.path.realpath("/run/current-system"),
        profile=command("powerprofilesctl", "get"),
        batteries=[battery(p) for p in supplies if read(p / "type") == "Battery"
                   and read(p / "scope") != "Device" and number(p / "present") != 0],
        external={p.name: number(p / "online") for p in supplies if (p / "online").exists()},
        brightness={p.name: [number(p / "actual_brightness"), number(p / "max_brightness")]
                    for p in Path("/sys/class/backlight").glob("*")},
        temperature_c={read(p / "type"): v / 1000 for p in Path("/sys/class/thermal").glob("thermal_zone*")
                       if (v := number(p / "temp")) is not None},
        cpu_total=sum(ticks), cpu_idle=sum(ticks[3:5]), counters=counters,
        cpu_policy={k: read(policy / k) for k in ("scaling_driver", "scaling_governor",
                    "energy_performance_preference", "scaling_min_freq", "scaling_max_freq")},
        pstate={k: number(cpu / "intel_pstate" / k) for k in ("min_perf_pct", "max_perf_pct", "no_turbo")},
        khz=[v for p in sorted(cpu.glob("cpufreq/policy*/scaling_cur_freq")) if (v := number(p)) is not None],
        cpu0_idle_us={read(p / "name"): number(p / "time") for p in (cpu / "cpu0/cpuidle").glob("state*")},
        package_states=read("/sys/kernel/debug/pmc_core/package_cstate_show") or None,
        wifi=command("nmcli", "-t", "-f", "TYPE,STATE", "device").splitlines(),
        radios={p.name: [read(p / "type"), read(p / "state")] for p in Path("/sys/class/rfkill").glob("*")},
        wifi_wake={p.name: read(p / "power/wakeup") for p in pci
                   if read(p / "vendor") == "0x14e4" and read(p / "device") == "0x4488"},
        sleep_mode=read("/sys/power/mem_sleep"), success=number(pm / "success"), fail=number(pm / "fail"),
        bluetooth_wake={p.name: read(p / "power/wakeup") for p in pci
                        if read(p / "vendor") == "0x14e4" and read(p / "device") == "0x5fa0"},
        rtc_alarms={p.name: read(p / "wakealarm") for p in Path("/sys/class/rtc").glob("rtc*")},
        lid={p.parent.name: read(p) for p in Path("/proc/acpi/button/lid").glob("*/state")},
        wake_irq=number("/sys/power/pm_wakeup_irq"),
        pci_active=[p.name for p in pci if read(p / "power/runtime_status") == "active"],
        processes=command("ps", "-eo", "comm,rss,pcpu", "--sort=-rss").splitlines()[:16],
    )


def compare(a, b, minutes=None, log=""):
    if not a["boot"] or a["boot"] != b["boot"] or b["elapsed"] <= a["elapsed"]:
        raise ValueError("Need ordered samples from the same boot")
    wall = b["elapsed"] - a["elapsed"]
    awake = b["awake"] - a["awake"]
    suspended = max(0., wall - awake)
    total = b["cpu_total"] - a["cpu_total"]
    result = dict(elapsed_s=wall, suspended_s=suspended, awake_s=awake,
                  cpu_percent=100 * (1 - (b["cpu_idle"] - a["cpu_idle"]) / total) if total else None)
    if awake > 0:
        for key, value in a.get("counters", {}).items():
            if key in b.get("counters", {}):
                result[key + "_per_awake_s"] = (b["counters"][key] - value) / awake
        idle = b.get("cpu0_idle_us", {})
        result["cpu0_idle_percent"] = {
            k: round((idle[k] - v) / (awake * 10000), 2)
            for k, v in a.get("cpu0_idle_us", {}).items()
            if v is not None and idle.get(k) is not None and idle[k] >= v
        }
    if minutes is not None:
        cycles = {k: b[k] - a[k] if None not in (a[k], b[k]) else None for k in ("success", "fail")}
        result.update(cycles, deep_entry="PM: suspend entry (deep)" in log,
                      s3_resume=bool(re.search(r"(?:Waking up from|Low-level resume from).*S3", log)),
                      short_sleep=suspended < minutes * 60 - 15, excess_awake=awake > 60)
        result["single_s3"] = (cycles == {"success": 1, "fail": 0} and result["deep_entry"]
                               and result["s3_resume"] and suspended > 0)
    x, y = a["batteries"], b["batteries"]
    if len(x) == len(y) == 1 and x[0]["name"] == y[0]["name"] and x[0]["source"] == y[0]["source"]:
        before, after = x[0], y[0]
        if None not in (before["wh"], after["wh"]):
            loss = before["wh"] - after["wh"]
            result["loss_wh"] = loss
            on_battery = (before["status"] == after["status"] == "Discharging"
                          and a["external"] == b["external"]
                          and all(value == 0 for value in a["external"].values()))
            if loss > 0 and on_battery:
                result["interval_w"] = 3600 * loss / wall
                if result.get("single_s3") and not result["short_sleep"] and awake <= min(60, suspended * .05):
                    result["sleep_estimate_w"] = 3600 * loss / suspended
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--count", type=int, default=1)
    parser.add_argument("--interval", type=float, default=60)
    parser.add_argument("--after", type=Path, help="Pre-suspend JSON sample")
    parser.add_argument("--minutes", type=float, help="Planned time asleep")
    args = parser.parse_args()
    if args.count < 1 or args.interval <= 0:
        parser.error("Use positive count and interval")
    if args.after or args.minutes is not None:
        if not args.after or not args.minutes or args.minutes <= 0 or args.count != 1:
            parser.error("Use --after FILE --minutes N for one interval")
        first = json.loads(args.after.read_text())
        last = sample()
        log = command("journalctl", "-k", "-b", "--since", first["time"].split("+")[0].replace("T", " ") + " UTC",
                      "--no-pager", "-g", "suspend entry|S3|suspend exit")
        last["comparison"] = compare(first, last, args.minutes, log)
        print(json.dumps(last))
        return
    first = previous = previous_ticks = None
    for _ in range(args.count):
        if previous:
            time.sleep(args.interval)
        row = sample()
        ticks = process_ticks() if args.count > 1 else {}
        if previous:
            row["interval"] = compare(previous, row)
            elapsed = row["interval"]["awake_s"]
            if elapsed > 0:
                row["interval"]["cpu_percent_by_name"] = busiest(
                    previous_ticks, ticks, elapsed, os.sysconf("SC_CLK_TCK"))
            row["since_start"] = compare(first, row)
        first = first or row
        previous, previous_ticks = row, ticks
        print(json.dumps(row), flush=True)


if __name__ == "__main__":
    main()
