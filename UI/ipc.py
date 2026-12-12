"""File-based IPC shared by the trainer windows and the UE4SS Lua mod."""

import os
import time

LOCALAPPDATA = os.environ.get("LOCALAPPDATA", "")
SAVED_DIR = os.path.join(LOCALAPPDATA, "PUKEY_GODDESS_SHOT_TRICK", "Saved")
STATUS_FILE = os.path.join(SAVED_DIR, "BCSTrainer_status.txt")
SEQ_FILE = os.path.join(SAVED_DIR, "BCSTrainer_seq.txt")


def read_status():
    """Return the latest status mapping, or None if missing/stale/incomplete."""
    try:
        modified = os.stat(STATUS_FILE).st_mtime
        if time.time() - modified > 5:
            return None
        with open(STATUS_FILE, "r", encoding="utf-8", errors="replace") as handle:
            text = handle.read()
    except OSError:
        return None

    lines = [line.rstrip("\r") for line in text.split("\n") if line.strip()]
    if not lines or lines[-1] != "END":
        return None

    data = {}
    for line in lines[:-1]:
        if "=" in line:
            key, value = line.split("=", 1)
            data[key] = value
    return data


MAX_GLASSES = 64


def parse_glasses(data):
    """Parse the per-glass status lines written by the Lua mod.

    Returns a list of dicts: index, label, alcohol, final, result,
    opened, known, drink. Entries are missing when no glasses are placed.
    """
    try:
        count = int(data.get("glass_count", 0))
    except (TypeError, ValueError):
        count = 0
    count = max(0, min(count, MAX_GLASSES))

    glasses = []
    for index in range(1, count + 1):
        raw = data.get("glass_%d" % index)
        if not raw:
            continue
        fields = raw.split("|", 7)
        if len(fields) < 8:
            continue

        def as_int(value):
            try:
                return int(value)
            except (TypeError, ValueError):
                return None

        glasses.append({
            "index": as_int(fields[0]) or index,
            "label": fields[1] or "?",
            "alcohol": as_int(fields[2]),
            "final": as_int(fields[3]),
            "result": as_int(fields[4]),
            "opened": fields[5] == "1",
            "known": fields[6] == "1",
            "drink": fields[7],
        })
    return glasses


def glass_list_text(glasses):
    """One-line-per-glass summary for the trainer windows."""
    if not glasses:
        return "酒杯：回合内未放置"
    parts = []
    for glass in glasses:
        parts.append("%d %s alc=%s final=%s result=%s%s" % (
            glass["index"], glass["label"],
            glass["alcohol"], glass["final"], glass["result"],
            "" if glass["known"] else " 未揭示"))
    return "\n".join(parts)


class TrainerIpc:
    """Sends commands through sequence-numbered files consumed by the Lua mod."""

    def __init__(self):
        self.next_seq = self.read_seq() + 1

    @staticmethod
    def read_seq():
        try:
            with open(SEQ_FILE, "r", encoding="utf-8") as handle:
                return max(0, int(handle.read().strip() or "0"))
        except (OSError, ValueError):
            return 0

    def send(self, command):
        if not os.path.isdir(SAVED_DIR):
            return False
        processed = self.read_seq()
        if processed >= self.next_seq:
            self.next_seq = processed + 1
        for _ in range(100):
            sequence = self.next_seq
            destination = os.path.join(SAVED_DIR, "BCSTrainer_cmd_%d.txt" % sequence)
            temporary = os.path.join(
                SAVED_DIR, "BCSTrainer_tmp_%d_%d.txt" % (os.getpid(), sequence))
            try:
                with open(temporary, "w", encoding="utf-8", newline="\n") as handle:
                    handle.write(command + "\n")
                os.rename(temporary, destination)
                self.next_seq = sequence + 1
                return True
            except FileExistsError:
                self.next_seq = sequence + 1
            except OSError:
                try:
                    os.remove(temporary)
                except OSError:
                    pass
                return False
        return False
