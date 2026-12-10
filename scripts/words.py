import argparse
from pathlib import Path
import struct


parser = argparse.ArgumentParser(description="Convert a little-endian binary to readmemh words.")
parser.add_argument("binary", type=Path)
parser.add_argument("memory", type=Path)
parser.add_argument("--depth", type=int, required=True)
args = parser.parse_args()
data = args.binary.read_bytes()
if len(data) % 4 or len(data) // 4 > args.depth:
    parser.error(f"expected a word-aligned image of at most {args.depth * 4} bytes, got {len(data)}")
words = [f"{word:08x}" for (word,) in struct.iter_unpack("<I", data)]
args.memory.write_text("\n".join(words + ["00100073"] * (args.depth - len(words))) + "\n", encoding="ascii")
print(f"{args.memory}: {len(data)} bytes, {len(words)} words")
