// Copyright (C) 2026 DOLFINx contributors
//
// This file is part of DOLFINx (https://www.fenicsproject.org)
//
// SPDX-License-Identifier:    LGPL-3.0-or-later

// Temporary diagnostic only; not part of the proposed DOLFINx change.
#include <basix/e-nce-rtc.h>
#include <iostream>

int main()
{
  std::cout << "Creating C++ NCE hexahedron degree 4" << std::endl;
  auto element = basix::element::create_nce<double>(
      basix::cell::type::hexahedron, 4,
      basix::element::lagrange_variant::legendre, false);
  std::cout << "Created element with " << element.dim() << " DOFs" << std::endl;
}
