#!/bin/bash
# Build with zig (https://ziglang.org): produces xinput1_3.dll
zig cc -target x86_64-windows-gnu -O2 -shared -o xinput1_3.dll hj8.c pads.c xinput1_3.def -lcfgmgr32 -Wl,--subsystem,windows
