#!/usr/bin/env python3
"""把编译日志末尾分段写成 GitHub annotation，便于读取实际失败原因。

GitHub 会截断过长的单条 annotation，因此按小块输出，并优先保留日志最后一段。
"""
from pathlib import Path
import re
import sys

CHUNK = 2800


def annotation(title, text):
    title = title.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A").replace(",", "%2C").replace(":", "%3A")
    text = text.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
    return f"::error title={title}::{text}"


def emit(title, text):
    text = text.strip("\n")
    if not text:
        return
    chunks = [text[i:i + CHUNK] for i in range(0, len(text), CHUNK)]
    total = len(chunks)
    for index, chunk in enumerate(reversed(chunks), 1):
        suffix = f" {index}/{total}" if total > 1 else ""
        print(annotation(title + suffix, chunk))


def main():
    if len(sys.argv) != 3:
        raise SystemExit("用法：annotate-compile-log.py <日志文件> <标题>")
    path = Path(sys.argv[1])
    if not path.is_file():
        print(annotation(sys.argv[2], "编译日志不存在，无法读取详细错误。"))
        return
    text = path.read_text(encoding="utf-8", errors="replace")
    text = re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]", "", text)
    lines = text.splitlines()

    errors = [line for line in lines[-400:]
              if re.search(r"error:|fatal error|No such file|\*\*\*|Error [0-9]|Error\b|undefined|Traceback|Assertion|failed", line, re.I)]
    if errors:
        emit(sys.argv[2] + " (errors)", "\n".join(errors[-40:]))

    tail = "\n".join(lines[-160:])
    if len(tail) > 12000:
        tail = tail[-12000:]
    emit(sys.argv[2] + " (tail)", tail or "编译日志为空。")


if __name__ == "__main__":
    main()
