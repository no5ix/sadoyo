# Architecture Decision Records

Use this directory for decisions that affect multiple features, ownership boundaries, data flow, public behavior, permissions, or long-term maintenance.

## When to write an ADR

Write a short record when a change:
- Introduces or removes a major subsystem or dependency.
- Changes ownership of shared state or commands.
- Establishes a cross-feature navigation or lifecycle rule.
- Changes permission, signing, privacy, persistence, or migration behavior.
- Chooses between materially different platform APIs or fallback strategies.

Do not write an ADR for routine local refactoring or every UI adjustment.

## Format

Name files `NNNN-short-title.md` and use:

```md
# NNNN. Decision title

- Status: proposed | accepted | superseded
- Date: YYYY-MM-DD
- Context: the problem and constraints.
- Decision: the chosen approach.
- Consequences: benefits, costs, risks, and migration/testing implications.
- Related code: paths and tests.
- Supersedes: prior ADR, if applicable.
```

Decisions must reflect an explicit design choice, not a guess about the code. Update status when the decision changes and link superseding records rather than silently rewriting history.

## Records

- 0001. Splash task liveness from status
- 0002. One island per display, one page
- 0003. Splash strip throughput only when at work
- 0004. A page opens on the display whose island was used
- 0005. Sadoyo owns its bundle identifier
- 0006. A page the pointer opened stays the pointer's page
- 0007. Per-application input source memory is a pure machine over bundle identity
- 0008. Every expanded page collapses on pointer exit
- 0009. A capture preview opens on the display it was taken on
- 0010. The island that shows a capture preview is in the picture
- 0011. A capture preview's row sits at the top of the island, beside a camera where there is one
- 0012. The compact island grows to fit a name
- 0013. The page the island draws is the page it is sized for
- 0014. The measured past is appended a reading at a time
- 0015. A drag that begins on the island's capture controls belongs to the region under them
- 0016. The Vim keyboard shares one global key mapping table with Super Key
- 0017. The trackpad contact stream has one listener
- 0018. The legacy clipboard history panel is native, and WebKit stays out of it
- 0019. A screenshot asks ScreenCaptureKit more than once, and a desktop that cannot be frozen is captured live
- 0020. The selection toolbar's Copy and Cut are ordinary clipboard writes
- 0021. The selection toolbar's panel never activates its own app
- 0022. A synthetic paste waits for the panel to let go of the keyboard
- 0023. A panel paste is delivered to the application, not to the keyboard focus
- 0024. Talkify is a feature inside SADOYO, not a second application
- 0025. Dictation opens and closes the island like every other presentation
- 0026. The live draft's words follow the island's width
- 0027. Dictation runs its services on the island's animation completion
- 0028. Dictation closes the island first and tidies itself on its completion
- 0029. The app roster and uninstaller scan read the Spotlight index first
- 0030. One shared AI engine owns provider configuration
- 0031. OpenClip runs the vendored selection-action engine inside Sadoyo
- 0032. AI and VV identity secrets live in plain files, not the Keychain
- 0033. TailRemote runs the vendored Tailscale remote-desktop host inside Sadoyo
- 0034. A clipboard paste is inserted the way Direct Dictation inserts
- 0035. The vendored TailRemote host carries Sadoyo's locked-session and LAN-lifecycle fixes
- 0036. Media Downloader is the standalone app's window and logic, ported into Sadoyo
