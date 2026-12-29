#!/usr/bin/env python3
"""Syntax check for the Swift sources on machines without a Swift toolchain.

Finds parse errors only. It does not type-check; build_app.sh does.

    pip install tree-sitter tree-sitter-swift
    python3 tools/check_syntax.py            # all of Sources/
    python3 tools/check_syntax.py FILE...
"""
import sys
from pathlib import Path

import tree_sitter
import tree_sitter_swift

parser = tree_sitter.Parser(tree_sitter.Language(tree_sitter_swift.language()))


def errors(node):
    if node.type == "ERROR" or node.is_missing:
        yield node
    for child in node.children:
        yield from errors(child)


root = Path(__file__).resolve().parent.parent
files = [Path(a) for a in sys.argv[1:]] or sorted((root / "Sources").rglob("*.swift"))
failed = 0
for f in files:
    for n in errors(parser.parse(f.read_bytes()).root_node):
        failed += 1
        print(f"{f}:{n.start_point[0] + 1}:{n.start_point[1] + 1}: {n.type}")
print(f"{len(files)} files, {failed} errors")
sys.exit(1 if failed else 0)
