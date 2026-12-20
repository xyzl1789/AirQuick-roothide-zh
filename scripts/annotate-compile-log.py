#!/usr/bin/env python3
"""把编译日志末尾写成 GitHub annotation，便于读取实际失败原因。"""
from pathlib import Path
import re
import sys


def annotation(title, text):
    title = title.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A").replace(",", "%2C").replace(":", "%3A")
    text = text.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
    return f"::error title={title}::{text}"


def main():
    if len(sys.argv) != 3:
        raise SystemExit("用法：annotate-compile-log.py <日志文件> <标题>")
    path = Path(sys.argv[1])
    if not path.is_file():
        print(annotation(sys.argv[2], "编译日志不存在，无法读取详细错误。"))
        return
    text = path.read_text(encoding="utf-8", errors="replace")
    text = re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]", "", text)
    tail = "\n".join(text.splitlines()[-100:])
    if len(tail) > 24000:
        tail = "（日志末尾摘要）\n" + tail[-24000:]
    print(annotation(sys.argv[2], tail or "编译日志为空。"))


if __name__ == "__main__":
    main()
