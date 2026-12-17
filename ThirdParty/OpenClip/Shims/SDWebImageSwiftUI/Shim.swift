// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Sadoyo shim: PopupView.swift imports SDWebImageSwiftUI but uses no symbol
// from it (the import is dead upstream). This module exists so the import
// resolves; it intentionally provides nothing.
import Foundation
