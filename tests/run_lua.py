#!/usr/bin/env python3
"""用 lupa（Lua 5.4）运行纯 Lua 测试/工具脚本，不依赖引擎。

用法（在仓库根目录）：
    pip install lupa
    python3 tests/run_lua.py tests/test_alchemy.lua
    python3 tests/run_lua.py tests/test_render.lua
    python3 tests/run_lua.py devtools/gen_layouts.lua
"""
import os
import sys

import lupa.lua54 as lupa

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main():
    if len(sys.argv) < 2:
        print(__doc__, file=sys.stderr)
        sys.exit(2)
    os.chdir(ROOT)
    rt = lupa.LuaRuntime(unpack_returned_tuples=True)
    rt.execute('package.path = "scripts/?.lua;tests/?.lua;" .. package.path')
    with open(sys.argv[1], "r", encoding="utf-8") as f:
        src = f.read()
    try:
        rt.execute(src)
    except lupa.LuaError as e:
        print("LUA ERROR:", e, file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
