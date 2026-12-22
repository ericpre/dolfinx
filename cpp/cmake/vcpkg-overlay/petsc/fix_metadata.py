# Copyright (C) 2015-2026 conda-forge contributors
# Copyright (C) 2026 Eric Prestat
#
# SPDX-License-Identifier: BSD-3-Clause
# Adapted from conda-forge/petsc-feedstock's fix_windows_metadata.py.
"""Make the staged PETSc package independent of its build directories."""

import os
import re
from pathlib import Path

root = Path(os.environ["PETSC_PACKAGE_DIR"])
source = Path(os.environ["PETSC_SOURCE_DIR"])
installed = Path(os.environ["PETSC_INSTALLED_DIR"])
msys = Path(os.environ["PETSC_MSYS_ROOT"])
python = Path(os.environ["PETSC_PYTHON"])
library_variables = (
    "PETSC_BLAS_LIBRARY",
    "PETSC_LAPACK_LIBRARY",
    "PETSC_MPI_LIBRARY",
)


def spellings(path: Path) -> list[str]:
    """Return common Windows and MSYS spellings of a path."""
    forward = path.as_posix()
    backward = forward.replace("/", "\\")
    return sorted(
        {forward, backward, backward.replace("\\", "\\\\")},
        key=len,
        reverse=True,
    )


replacements: list[tuple[list[str], str]] = []


def add_replacement(path: Path, replacement: str) -> None:
    """Register all path spellings for replacement."""
    replacements.append((spellings(path), replacement))


for variable in library_variables:
    library = Path(os.environ[variable])
    add_replacement(library, f"${{PETSC_DIR}}/lib/{library.name}")

for path in (source, installed, root):
    add_replacement(path, "${PETSC_DIR}")
add_replacement(python, "python")

# Build tools are not part of the package. Let the consumer's PATH resolve them.
for directory in (msys / "usr" / "bin", msys / "usr" / "libexec"):
    for spelling in spellings(directory):
        for separator in ("/", "\\"):
            replacements.append(([spelling + separator], ""))
add_replacement(msys, "")

files = list(root.glob("include/petsc*.h"))
for directory in (root / "include" / "petsc", root / "lib" / "petsc"):
    if directory.exists():
        files.extend(path for path in directory.rglob("*") if path.is_file())
files.append(root / "lib" / "pkgconfig" / "PETSc.pc")

replacements.sort(key=lambda item: max(map(len, item[0])), reverse=True)
normalized = 0
for path in files:
    data = path.read_bytes()
    if b"\0" in data:
        continue
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        continue

    for old_spellings, new in replacements:
        for old in old_spellings:
            text = text.replace(old, new)

    if path.parent == root / "lib" / "petsc" / "conf":
        # Consumers such as petsc4py set these variables. Assignments here
        # would either select the build architecture or become self-references.
        text = (
            "\n".join(
                line
                for line in text.splitlines()
                if not re.match(r"^\s*PETSC_(?:DIR|ARCH)\s*[:?+]?=", line)
            )
            + "\n"
        )

    if path.name == "PETSc.pc":
        lines = []
        for line in text.splitlines():
            key = line.split("=", 1)[0]
            values = {
                "prefix": "${pcfiledir}/../..",
                "exec_prefix": "${prefix}",
                "includedir": "${prefix}/include",
                "libdir": "${prefix}/lib",
                "ccompiler": "cl",
                "cxxcompiler": "cl",
                "mpiexec": "mpiexec.exe -localonly",
            }
            if key in values:
                line = key + "=" + values[key]
            elif line.startswith("Cflags:") and "-Zc:preprocessor" not in line:
                line += " -Zc:preprocessor"
            elif line.startswith("Libs.private:"):
                names = []
                for variable in library_variables:
                    name = Path(os.environ[variable]).stem
                    names.append(name[3:] if name.startswith("lib") else name)
                libraries = " ".join(f"-l{name}" for name in names)
                line = (
                    f"Libs.private: -L${{libdir}} {libraries} "
                    "-lGdi32 -lUser32 -lAdvapi32 -lKernel32 -lWs2_32"
                )
            lines.append(line)
        text = "\n".join(lines) + "\n"

    for path_root in (source, installed, root, msys):
        if any(value in text for value in spellings(path_root)):
            raise RuntimeError(f"Build path remains in {path}: {path_root}")

    if text.encode("utf-8") != data:
        path.write_text(text, encoding="utf-8", newline="\n")
        normalized += 1

print(f"Normalized {normalized} PETSc metadata files")
