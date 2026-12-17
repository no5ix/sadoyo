// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Sadoyo shim: vendored OpenClip files import SDWebImageSVGCoder next to
// SDWebImage. Both symbols live in the SDWebImage shim; this module only
// re-exports them so the imports resolve.
@_exported import SDWebImage
