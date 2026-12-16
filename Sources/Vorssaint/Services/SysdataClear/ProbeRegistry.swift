// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Adapted from "System Data Unpacked" v0.3.7 (MIT License,
// Copyright (c) 2026 Yigit Can Polat); see ThirdPartyNotices.

import Foundation

/// Every probe the Sysdata Clear scan runs, in display order.
enum SysdataClearProbeRegistry {
    static let all: [any SysdataClearStorageProbe] = [
        SysdataClearSnapshotProbe(), SysdataClearSimulatorProbe(), SysdataClearRuntimeProbe(),
        SysdataClearXcodeProbe(), SysdataClearPackageProbe(),
        SysdataClearDeveloperToolProbe(), SysdataClearLogProbe(), SysdataClearTempProbe(),
        SysdataClearDockerProbe(), SysdataClearVirtualMachineProbe(),
        SysdataClearTrashProbe(), SysdataClearBackupProbe(), SysdataClearSharedProbe(),
        SysdataClearAndroidProbe(), SysdataClearAppCacheProbe(), SysdataClearAppDataProbe(),
        SysdataClearProjectProbe(), SysdataClearSystemProbe(),
    ]
}
