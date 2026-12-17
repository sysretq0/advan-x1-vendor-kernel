#!/usr/bin/env python3
"""Audit stock module coverage: which stock modules can we build, and which
config symbols are we missing?

Maps each stock module name (from config/modules.load*) to the CONFIG symbol
that builds it, by scanning the tree's Kbuild files for
`obj-$(CONFIG_X) += <name>.o` / `obj-<...> += <name>/`, then reports against a
generated .config.

Usage:
  audit-modules.py --tree . --config out/.config
"""
import argparse
import os
import re
import sys

OBJ = re.compile(r'^\s*obj-\$\((CONFIG_[A-Z0-9_]+)\)\s*\+?=\s*(\S.*)$')
OBJ_PLAIN = re.compile(r'^\s*obj-(?:m|y)\s*\+?=\s*(\S.*)$')


def targets(rhs):
    """Names a kbuild line contributes a module (or subdir) for."""
    for tok in rhs.split():
        tok = tok.rstrip('\\')
        if not tok:
            continue
        if tok.endswith('/'):
            yield tok.rstrip('/')
        elif tok.endswith('.o'):
            yield tok[:-2]


def scan(tree):
    """module_base -> (config_symbol, dir) best-effort map."""
    m = {}
    for root, dirs, files in os.walk(tree):
        dirs[:] = [d for d in dirs if d not in ('.git', 'out', 'documentation')]
        for fn in ('Makefile', 'Kbuild'):
            p = os.path.join(root, fn)
            if not os.path.isfile(p):
                continue
            try:
                with open(p, errors='ignore') as fh:
                    for line in fh:
                        mo = OBJ.match(line)
                        if mo:
                            sym, rhs = mo.group(1), mo.group(2)
                            rel = os.path.relpath(root, tree)
                            for base in targets(rhs):
                                m.setdefault(base, (sym, rel))
                            continue
                        mp = OBJ_PLAIN.match(line)
                        if mp:
                            rel = os.path.relpath(root, tree)
                            for base in targets(mp.group(1)):
                                m.setdefault(base, ('CONFIG_MODULES', rel))
            except OSError:
                pass
    return m


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--tree', required=True)
    ap.add_argument('--config', required=True)
    ap.add_argument('--repo', required=True)
    args = ap.parse_args()

    want = []
    for name in ('modules.load', 'modules.load.vendor_ramdisk', 'modules.load.recovery'):
        p = os.path.join(args.repo, 'config', name)
        if os.path.isfile(p):
            want += [l.strip() for l in open(p) if l.strip() and not l.startswith('#')]
    want = sorted(set(m[:-3] if m.endswith('.ko') else m for m in want))

    cfg = {}
    for line in open(args.config):
        if line.startswith('CONFIG_') and '=' in line:
            k, v = line.strip().split('=', 1)
            cfg[k] = v

    modmap = scan(args.tree)

    buildable, need_enable, no_symbol, no_source = [], [], [], []
    for name in want:
        hit = modmap.get(name)
        if not hit:
            # fall back: directory of that name exists?
            cand = [d for d in os.listdir(args.tree) if False]
            no_symbol.append(name)
            continue
        sym, d = hit
        val = cfg.get(sym)
        if val == 'm':
            buildable.append((name, sym))
        elif val == 'y':
            buildable.append((name, sym + ' (built-in)'))
        elif val is None:
            need_enable.append((name, sym, d))
        else:
            need_enable.append((name, sym, d))

    print(f'stock modules listed: {len(want)}')
    print(f'  already =m/=y : {len(buildable)}')
    print(f'  symbol exists but off  : {len(need_enable)}')
    print(f'  no obj-$(CONFIG) rule  : {len(no_symbol)}')
    print()
    if need_enable:
        print('== enable these (append to config/advan-x1-modules.configfrag) ==')
        for name, sym, d in need_enable:
            print(f'CONFIG_{sym[7:]}=m\t# {name}  ({d})')
    if no_symbol:
        print('\n== no kbuild rule found (source gap or non-module) ==')
        for n in no_symbol:
            print(f'  {n}')


if __name__ == '__main__':
    main()
