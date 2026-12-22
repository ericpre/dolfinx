# Temporary diagnostic only; not part of the proposed DOLFINx change.
import ctypes
import os
import sys

import numpy as np

import basix

openblas = ctypes.CDLL("openblas.dll")
openblas.openblas_get_corename.restype = ctypes.c_char_p
openblas.openblas_get_config.restype = ctypes.c_char_p
print(f"OpenBLAS core: {openblas.openblas_get_corename().decode()}", flush=True)
print(f"OpenBLAS config: {openblas.openblas_get_config().decode()}", flush=True)

family = getattr(basix.ElementFamily, sys.argv[1])
cell = getattr(basix.CellType, sys.argv[2])
degree = int(sys.argv[3])
dtype = np.float32 if sys.argv[4] == "float32" else np.float64
variant = (
    getattr(basix.LagrangeVariant, sys.argv[5])
    if len(sys.argv) > 5
    else basix.LagrangeVariant.unset
)
print(
    f"Creating {family=} {cell=} {degree=} {dtype=} {variant=} "
    f"OPENBLAS_NUM_THREADS={os.environ.get('OPENBLAS_NUM_THREADS')}",
    flush=True,
)
element = basix.create_element(
    family, cell, degree, lagrange_variant=variant, dtype=dtype
)
print(f"Created element with {element.dim} DOFs", flush=True)
