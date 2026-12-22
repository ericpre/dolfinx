#!/usr/bin/env bash
# Temporary diagnostic only; not part of the proposed DOLFINx change.
set +e
export PYTHONUNBUFFERED=1
export PYTHONDONTWRITEBYTECODE=1

CRASH='unit/fem/test_petsc_discrete_operators.py::TestPETScDiscreteOperators::test_nonaffine_discrete_operator_petsc'
CFFI='unit/fem/test_petsc_custom_assembler.py::test_custom_mesh_loop_petsc_rank2[set_vals_cffi-cffi_abi]'
NUMBA='unit/fem/test_petsc_custom_assembler.py::test_custom_mesh_loop_petsc_rank2[set_vals_numba-numba]'
CTYPES='unit/fem/test_petsc_custom_assembler.py::test_custom_mesh_loop_petsc_rank2[set_vals_ctypes-ctypes]'

run_case() {
  label="$1"
  shift
  printf '\n===== %s =====\n' "$label"
  "$@"
  status=$?
  printf '===== %s EXIT=%s =====\n' "$label" "$status"
}

run_matrix() {
  label="$1"
  run_case "$label crash alone" python -X faulthandler -u -m pytest -vv -s -m petsc4py "$CRASH"
  run_case "$label cffi alone" python -X faulthandler -u -m pytest -vv -s -m petsc4py "$CFFI"
  run_case "$label cffi then crash" python -X faulthandler -u -m pytest -vv -s -m petsc4py "$CFFI" "$CRASH"
  run_case "$label numba then crash" python -X faulthandler -u -m pytest -vv -s -m petsc4py "$NUMBA" "$CRASH"
  run_case "$label ctypes then crash" python -X faulthandler -u -m pytest -vv -s -m petsc4py "$CTYPES" "$CRASH"
}

use_kernel() {
  python - "$1" <<'PY'
import os
from pathlib import Path
import shutil
import sys
import dolfinx.la._petsc_kernels as kernels

source = Path(sys.argv[1])
target = Path(kernels.__file__)
shutil.copyfile(source, target)
for cache in target.parent.glob('__pycache__/_petsc_kernels*.pyc'):
    cache.unlink()
print(f'Installed {source} as {target}', flush=True)
PY
}

KERNEL_PATH=$(python -c 'import dolfinx.la._petsc_kernels as k; print(k.__file__)')
export KERNEL_PATH
PATCHED_KERNEL="$RUNNER_TEMP/patched_petsc_kernels.py"
BASE_KERNEL="$RUNNER_TEMP/base_petsc_kernels.py"
python - <<'PY'
import os
from pathlib import Path
source = Path(os.environ['KERNEL_PATH'])
target = Path(os.environ['RUNNER_TEMP']) / 'patched_petsc_kernels.py'
target.write_bytes(source.read_bytes())
print(f'Saved {source} as {target}', flush=True)
PY

git -C "$GITHUB_WORKSPACE/dolfinx-src" fetch --depth=1 origin b015683e60
git -C "$GITHUB_WORKSPACE/dolfinx-src" show b015683e60:python/dolfinx/la/_petsc_kernels.py > "$BASE_KERNEL"

run_case 'direct Basix NCE construction' python -X faulthandler -u -c '
import numpy as np
from basix.ufl import element
for i in range(100):
    print(i, flush=True)
    element("NCE", "hexahedron", 4, dtype=np.float64)
'

run_matrix 'patched'
use_kernel "$BASE_KERNEL"
run_matrix 'base'
use_kernel "$PATCHED_KERNEL"

exit 0
