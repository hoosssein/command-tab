#!/usr/bin/env python3
"""Prints the exception and the crashed thread of a macOS crash report (.ips). Used by CI after a crash."""
import json
import sys


def main(path: str) -> None:
    with open(path, encoding="utf-8") as f:
        _header, body = f.read().split("\n", 1)
    report = json.loads(body)
    print("--- crash report:", path)
    print("exception:", report.get("exception"))
    print("termination:", report.get("termination", {}).get("indicator"))
    images = report.get("usedImages", [])
    for thread in report.get("threads", []):
        if not thread.get("triggered"):
            continue
        print("crashed thread:", thread.get("queue") or thread.get("name") or thread.get("id"))
        for frame in thread.get("frames", [])[:30]:
            index = frame.get("imageIndex")
            image = images[index].get("name", "?") if index is not None and index < len(images) else "?"
            where = f'{frame.get("sourceFile", "")}:{frame.get("sourceLine", "")}' if frame.get("sourceFile") else ""
            print(f'  {image:28} {frame.get("symbol", "?")} +{frame.get("symbolLocation", 0)} {where}')


if __name__ == "__main__":
    main(sys.argv[1])
