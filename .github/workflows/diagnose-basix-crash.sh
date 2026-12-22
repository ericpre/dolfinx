#!/usr/bin/env bash
# Temporary diagnostic only; not part of the proposed DOLFINx change.
set +e
export PYTHONUNBUFFERED=1
export PYTHONDONTWRITEBYTECODE=1

run_case() {
  label="$1"
  shift
  printf '\n===== %s =====\n' "$label"
  "$@"
  status=$?
  printf '===== %s EXIT=%s =====\n' "$label" "$status"
}

REPRO="$GITHUB_WORKSPACE/dolfinx-src/.github/workflows/basix_repro.py"
CPP_REPRO="$GITHUB_WORKSPACE/dolfinx-src/.github/workflows/basix_repro.cpp"
CPP_EXE="$RUNNER_TEMP/basix_repro.exe"

printf 'Debugger locations\n'
command -v lldb
command -v cdb
command -v gflags

run_case 'Basix compile flags' cat "$GITHUB_WORKSPACE/basix/cpp/build/CMakeFiles/basix.dir/flags.make"
run_case 'Basix cache settings' grep -E 'CMAKE_(BUILD_TYPE|CXX_FLAGS)|BLAS|LAPACK' "$GITHUB_WORKSPACE/basix/cpp/build/CMakeCache.txt"

run_case 'Python and DLL inventory' python - <<'PY'
import ctypes
import os
from pathlib import Path
import subprocess

import numpy as np
import basix

print(f"basix: {basix.__file__}")
print(f"Basix package DLLs: {list(Path(basix.__file__).parent.glob('*.dll'))}")
np.show_config()
kernel32 = ctypes.WinDLL("kernel32")
kernel32.GetModuleHandleW.argtypes = [ctypes.c_wchar_p]
kernel32.GetModuleHandleW.restype = ctypes.c_void_p
kernel32.GetModuleFileNameW.argtypes = [ctypes.c_void_p, ctypes.c_wchar_p, ctypes.c_uint32]
kernel32.GetModuleFileNameW.restype = ctypes.c_uint32
for name in ("openblas.dll", "basix.dll", "libblas.dll", "liblapack.dll", "libcblas.dll", "msvcp140.dll", "vcruntime140.dll"):
    handle = kernel32.GetModuleHandleW(name)
    if handle:
        path = ctypes.create_unicode_buffer(32768)
        kernel32.GetModuleFileNameW(handle, path, len(path))
        print(f"LOADED {name}: {path.value}")
    else:
        print(f"NOT LOADED {name}")
openblas = ctypes.CDLL("openblas.dll")
openblas.openblas_get_config.restype = ctypes.c_char_p
print(f"OpenBLAS threads: {openblas.openblas_get_num_threads()}")
print(f"OpenBLAS config: {openblas.openblas_get_config().decode()}")
subprocess.run(["tasklist", "/m", "/fi", f"pid eq {os.getpid()}"])
PY

run_case 'Python NCE hexahedron 4 Legendre' \
  python -X faulthandler "$REPRO" N1E hexahedron 4 float64 legendre
run_case 'Python NCE hexahedron 4 unset variant control' \
  python -X faulthandler "$REPRO" N1E hexahedron 4 float64 unset
run_case 'Python NCE hexahedron 4 one BLAS thread' \
  env OPENBLAS_NUM_THREADS=1 python -X faulthandler "$REPRO" N1E hexahedron 4 float64 legendre
run_case 'Python NCE hexahedron 4 two BLAS threads' \
  env OPENBLAS_NUM_THREADS=2 python -X faulthandler "$REPRO" N1E hexahedron 4 float64 legendre
run_case 'Python NCE hexahedron 4 Nehalem kernel' \
  env OPENBLAS_CORETYPE=Nehalem OPENBLAS_NUM_THREADS=1 \
  python -X faulthandler "$REPRO" N1E hexahedron 4 float64 legendre
run_case 'Python NCE quadrilateral 4 Legendre' \
  python -X faulthandler "$REPRO" N1E quadrilateral 4 float64 legendre
run_case 'Python NCE hexahedron 3 Legendre' \
  python -X faulthandler "$REPRO" N1E hexahedron 3 float64 legendre
run_case 'Python NCE hexahedron 2 Legendre' \
  python -X faulthandler "$REPRO" N1E hexahedron 2 float64 legendre
run_case 'Python NCE hexahedron 1 Legendre' \
  python -X faulthandler "$REPRO" N1E hexahedron 1 float64 legendre
run_case 'Python RT hexahedron 4 Legendre' \
  python -X faulthandler "$REPRO" RT hexahedron 4 float64 legendre
run_case 'Python Lagrange hexahedron 4 GLL warped' \
  python -X faulthandler "$REPRO" P hexahedron 4 float64 gll_warped
run_case 'Python NCE hexahedron 4 float32 Legendre' \
  python -X faulthandler "$REPRO" N1E hexahedron 4 float32 legendre

run_case 'Compile C++ NCE repro' env MSYS_NO_PATHCONV=1 \
  cl /nologo /std:c++20 /EHsc /MD \
  /DMDSPAN_USE_PAREN_OPERATOR=1 /DMDSPAN_USE_BRACKET_OPERATOR=0 \
  -I"$LIBRARY_PREFIX/include" "$CPP_REPRO" /Fe"$CPP_EXE" \
  /link /LIBPATH:"$LIBRARY_PREFIX/lib" basix.lib openblas.lib
if [ -f "$CPP_EXE" ]; then
  run_case 'C++ NCE hexahedron 4 default' "$CPP_EXE"
  run_case 'C++ NCE hexahedron 4 one BLAS thread' env OPENBLAS_NUM_THREADS=1 "$CPP_EXE"
  run_case 'C++ NCE hexahedron 4 Nehalem kernel' \
    env OPENBLAS_CORETYPE=Nehalem OPENBLAS_NUM_THREADS=1 "$CPP_EXE"
fi

PYTHON_WIN=$(python -c 'import sys; print(sys.executable)')
REPRO_WIN=$(cygpath -w "$REPRO")
if command -v lldb >/dev/null 2>&1; then
  LLDB_WIN=$(cygpath -w "$(command -v lldb)")
  run_case 'LLDB version' env MSYS_NO_PATHCONV=1 "$LLDB_WIN" --version
  run_case 'LLDB Python NCE hexahedron 4' \
    env MSYS_NO_PATHCONV=1 "$LLDB_WIN" --batch \
    -o run -o 'thread backtrace all' -- \
    "$PYTHON_WIN" -X faulthandler "$REPRO_WIN" N1E hexahedron 4 float64 legendre
elif command -v cdb >/dev/null 2>&1; then
  CDB_WIN=$(cygpath -w "$(command -v cdb)")
  run_case 'CDB Python NCE hexahedron 4' \
    env MSYS_NO_PATHCONV=1 "$CDB_WIN" -c 'g; kv; q' \
    "$PYTHON_WIN" -X faulthandler "$REPRO_WIN" N1E hexahedron 4 float64 legendre
fi

run_case 'Install OpenBLAS 0.3.33 control' \
  conda install -y 'openblas=0.3.33=pthreads_*'
run_case 'Python NCE hexahedron 4 OpenBLAS 0.3.33' \
  python -X faulthandler "$REPRO" N1E hexahedron 4 float64 legendre
if [ -f "$CPP_EXE" ]; then
  run_case 'C++ NCE hexahedron 4 OpenBLAS 0.3.33' "$CPP_EXE"
fi

run_case 'Application crash events' powershell.exe -NoProfile -Command \
  'Get-WinEvent -FilterHashtable @{LogName="Application"; Id=1000; StartTime=(Get-Date).AddMinutes(-30)} -ErrorAction SilentlyContinue | Select-Object -First 20 TimeCreated, Message | Format-List'

exit 0
