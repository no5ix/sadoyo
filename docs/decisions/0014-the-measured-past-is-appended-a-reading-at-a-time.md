# 0014. The measured past is appended a reading at a time, not rewritten whole

- Status: accepted
- Date: 2026-12-05
- Context: The Splash dashboard polls its engine once a second by default
  (`NotchSplashSupport.defaultInterval = 1`) and records every reading into
  `NotchSplashHistoryStore`, which kept the whole history as one JSON document
  (`~/Library/Application Support/<bundle id>/Splash/history.json`) and rewrote
  that document on a thirty-second throttle
  (`writeInterval = 30`). The keeping is a month of readings, thinned only
  every six hours (`historyCleanupInterval`), so the in-memory sample list
  grows between cleanings: a running session measured 21,065 samples, 15,962 of
  them one second apart, in a 2,005,033-byte file. Activity Monitor showed
  Sadoyo with 4.63 GB written against 200.1 MB read. `proc_pid_rusage`
  (`ri_diskio_byteswritten`) measured the process writing 2.01 MB every 30
  seconds, about 5.8 GB a day, and the only file of that size touched on that
  cadence was the history document. The store was paying the size of the
  document for the cost of a reading, and paying it at the same rate over an
  engine at rest, where a reading keeps nothing; the chart draws ten minutes
  (`chartWindowSeconds = 600`) out of a file of a megabyte and a half.
- Decision: A reading costs a line, and the document is rewritten by the
  journal's growth.
  - `NotchSplashHistoryStore` keeps two files in the same private container:
    `history.json` (the archive: everything kept, thinned and capped by the
    thirty-day keeping, version 2) and `history.journal` (the readings recorded
    since that archive was written, one JSON document per line, `JournalEntry`).
  - `record(status:instanceKey:at:calendar:)` appends one line, and rewrites
    the archive only at `journalLinesBeforeArchiving` (7,200 lines), which is
    the archive's own megabyte every two hours of a one-second poll. `flush` and
    `clean` rewrite the archive and empty the journal; the archive is on disk
    before the journal is emptied, so a failure between the two costs the thin
    version of readings the archive answers, never the readings.
  - A reading that keeps nothing appends nothing: `record` compares the
    reading's sample and counters with what the keeping took, and a server that
    answers no figures and the same counters leaves the journal unopened. A
    session over an engine at rest writes no disk.
  - `load` reads the archive, then replays the journal in the order the readings
    were measured. `NotchSplashHistory.record(sample:counters:at:calendar:)` is
    the one keeping of a reading, used by the live path and the replay alike, so
    a reading read back is the reading that was measured - the same sample, the
    same day's tokens, the same counters' baseline.
  - A journal line that cannot be decoded is skipped: the last line of an
    appended file is the line a crash can tear, and the readings around it are
    still the past. Version 1 archives are read as they stand - the document
    shape is unchanged - and take the new shape when they are next archived.
  - `PrivateFileStore.append(_:to:)` is the owner-only append beside
    `PrivateFileStore.write(_:to:)`. A document is written atomically; a journal
    is created owner-only and appended to.
- Consequences: The dashboard's disk writes fall from 5.8 GB a day to about
  20 MB - the readings' own eight megabytes, and an archive of a megabyte every
  two hours - and to nothing over a resting engine. A crash now costs the last
  seconds of readings, not the last half minute, and those readings stay
  readable in the journal. The store is no longer a single file, so a reader,
  a backup, and any cleanup of the Splash folder must count `history.journal`
  beside `history.json`. The in-memory sample list still grows between
  archives, to the keeping plus the journal's readings (about 14,600), which is
  what the archive is thinned from. Tests measure the shape directly: a
  session's readings leave the archive's bytes untouched and cost one line each,
  an engine at rest appends nothing, the journal is emptied into the archive at
  its limit, and an archive written before the journal existed is read and
  appended to.
- Related code: `Sources/Vorssaint/Services/Notch/NotchSplashHistory.swift`
  (`NotchSplashHistoryStore`, `JournalEntry`, `NotchSplashHistory.record(sample:counters:at:calendar:)`),
  `Sources/Vorssaint/Services/PrivateFileStore.swift` (`append`),
  `Sources/Vorssaint/Services/Notch/NotchSplashSupport.swift`
  (`recordHistory`, `historyCleanupInterval`), `Tests/NotchSplashTests.swift`
  ("splash history appends a reading and does not rewrite the file", "splash
  history writes nothing when a reading has nothing in it", "splash history
  empties the journal into the archive", "splash history reads the archive
  written before the journal existed").
