// MenuItemImageVisibility.swift
// OpenClip
//
// Opts AppKit menu items back into showing their image on macOS 27, where AppKit hides images for apps linked against the 27 SDK.
import AppKit

extension NSMenuItem {
    // Sadoyo: the pinned SDK (MacOSX26) predates macOS 27, so
    // `NSMenuItem.preferredImageVisibility` does not exist at compile time. The
    // upstream body opts menu-item images back in on macOS 27 for apps linked
    // against the 27 SDK; Sadoyo links against the 26 SDK, where AppKit keeps
    // showing images, so the opt-in is unnecessary. No-op, same call sites.
    func preferVisibleImage() {}
}
