#!/usr/bin/env python3
# Prints a log with the build's secrets replaced. Used before any log is shown or kept.
# usage: redact.py <log file> <secret source file>...
# Every token of 16+ characters in the secret source files is replaced.
import sys

log_path = sys.argv[1]
tokens = set()
for path in sys.argv[2:]:
    with open(path, encoding="utf-8") as f:
        for line in f:
            for tok in line.split():
                if len(tok) >= 16:
                    tokens.add(tok)

text = open(log_path, encoding="utf-8", errors="replace").read()
for tok in sorted(tokens, key=len, reverse=True):
    text = text.replace(tok, "<redacted>")
sys.stdout.write(text)
