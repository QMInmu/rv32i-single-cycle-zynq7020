import argparse
from pathlib import Path
import re


SPIKE = re.compile(r"core\s+\d+:\s+\d+\s+(0x[\da-f]+)\s+\((0x[\da-f]+)\)(.*)")
REG = re.compile(r"\bx\s*(\d+)\s+(0x[\da-f]+)")
MEM = re.compile(r"\bmem\s+(0x[\da-f]+)(?:\s+(0x[\da-f]+))?")


def spike_commits(path):
    for line in path.read_text(encoding="ascii", errors="replace").splitlines():
        match = SPIKE.fullmatch(line)
        if not match:
            continue
        pc, opcode, effects = match.groups()
        pc = int(pc, 16)
        if not 0x80000000 <= pc < 0x80000400:
            continue
        rd, value = 0, 0
        if match := REG.search(effects):
            rd = int(match[1])
            value = int(match[2], 16) if rd else 0
        mode, address, data = "-", 0, 0
        if match := MEM.search(effects):
            mode = "W" if match[2] is not None else "R"
            address = int(match[1], 16)
            if mode == "W":
                data = int(match[2], 16)
        yield pc, int(opcode, 16), rd, value, mode, address, data
        if mode == "W" and address == 0x80000400:
            break


def rtl_commits(path):
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        if line.startswith("COMMIT "):
            _, pc, opcode, rd, value, mode, address, data = line.split()
            yield int(pc, 16), int(opcode, 16), int(rd), int(value, 16), mode, int(address, 16), int(data, 16)


parser = argparse.ArgumentParser()
parser.add_argument("rtl", type=Path)
parser.add_argument("spike", type=Path)
args = parser.parse_args()
rtl, spike = list(rtl_commits(args.rtl)), list(spike_commits(args.spike))
if not rtl or len(rtl) != len(spike):
    raise SystemExit(f"Commit count differs: RTL {len(rtl)}, Spike {len(spike)}")
for i, (observed, expected) in enumerate(zip(rtl, spike), start=1):
    if observed != expected:
        def fields(item):
            return f"pc={item[0]:08x} op={item[1]:08x} x{item[2]}={item[3]:08x} {item[4]} {item[5]:08x} {item[6]:08x}"
        raise SystemExit(f"Commit {i}\nRTL:   {fields(observed)}\nSpike: {fields(expected)}")
print(f"SPIKE_DIFF_PASS commits={len(rtl)}, PC/opcode/register/memory effects match")
