# Changelog

All notable changes to UDaInkPrompt are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project uses semantic versioning.

## [Unreleased]

### Planned

- Structured realm / power-system editor with consistency checks
- Streaming output in the comparison sheet
- Automatic context summarization for very long projects
- Optional paragraph-level provenance and generation history

## [1.1.0] - 2026-11-30

### Added

- Book export from the File menu (`⌘E`) and the workbench toolbar, with Markdown, PDF, DOCX and TXT output from one shared manuscript model.
- Scope selection for the whole book, current volume, current part or current chapter.
- Clean manuscript output: cover page, table of contents, volume/part/chapter headings and prose only. Chapter outlines, prompts, assets and rehearsal transcripts are excluded.
- Empty chapters are skipped without placeholder text; their parent volume and part headings stay in place. The completion notice reports exported and skipped chapter counts.
- A4 book layout for PDF and DOCX: Songti 12 pt body, Heiti headings, 1.5 line spacing, two-character first-line indent, page numbers, and real page numbers in the PDF TOC. DOCX uses a Word TOC field that updates on open.
- Batch export to one folder: choose several formats and generate same-name files with different extensions.
- Export preview with scope-specific file names, chapter counts and overwrite confirmation for existing files.

### Changed

- The application version is unified at `1.1.0` across the app bundle, settings screen and release notes.

## [1.0.0] - 2026-11-29

The first public open-source release.

### Added

- A new synthetic example project, 《照夜行》. It covers two volumes, four parts and twelve chapters, seven prompt assets, hierarchical numbering and a rehearsal session.
- Public project documentation for building, contributing, security and the `.udaink` file format.
- GitHub Actions CI for `swift build`, `swift test` and debug `.app` bundling.

### Changed

- The application version is unified at `1.0.0` across the app bundle, settings screen and release notes.
- The README now links to the public repository and release page, with CI and license badges.
- Example content was regenerated and no longer depends on the earlier 《青云问道》 fixture.

### Fixed

- The chapter-directory generation sheet no longer seeds the supplementary instruction field with the stray default `12`.
- The chapter prose and outline text editors now track the centre pane width. Resizing the window reflows wrapped lines instead of leaving the text view at its old fixed width.
- The right inspector no longer renders its redundant header block or the prompt-layer stacking footnote.

## [0.1.19] - 2026-11-29

### Fixed

- The chapter-directory generation sheet no longer seeds the supplementary instruction field with the stray default `12`.
- The chapter prose and outline text editors now track the centre pane width. Resizing the window reflows wrapped lines instead of leaving the text view at its old fixed width.

## [0.1.18] - 2026-11-29

### Changed

- The right inspector no longer renders its header block (type label, full hierarchy path and count subtitle). It now starts directly with model routing.
- The prompt-layer footnote that explained the global → volume → part → chapter stacking order was removed.

## [0.1.17] - 2026-11-29

### Changed

- Volume, part and chapter pages now put the number and title on one line at the same size; there is no small number badge above the title.
- The part page no longer shows the “所属卷” line under the title.
- Volume and part directories use one horizontal row per item: fixed number column, fixed title column and a flexible summary column. The summary is no longer stacked under the name.
- The right inspector shows the full volume/part/chapter path once in its header. The subtitle keeps only counts, and prompt-layer rows use plain layer names (全局 / 卷 / 篇 / 本章) instead of repeating titles.

## [0.1.16] - 2026-11-29

### Added

- Volume pages now have a **篇目录** below the volume outline. It lists part number, title and one-line summary in place, and each row opens the corresponding part. **生成篇目录** creates titles and summaries only; it never auto-creates chapters. Results can be appended or replace the whole volume, with a destructive confirmation for replacement.
- Part pages now have a **章目录** below the part outline. It lists chapter number, title and one-line summary in place, and each row opens the chapter. Chapter-list generation keeps its append/replace choice; replacement requires confirmation.
- Parts and chapters now store a one-line summary in their own `summary.md`. It is independent from the outline/prompt fields and defaults to empty when absent.
- A draggable horizontal divider on volume, part and chapter pages. The default split is 40% top / 60% bottom; each page type remembers its own ratio.

### Changed

- The chapter page no longer uses the **正文 / 章大纲** segmented control. Chapter outline sits above prose, and both remain directly editable.
- Volume and part pages use the same stacked structure: outline on top, directory below.
- Generating prose automatically injects the volume outline, part outline and chapter outline in that order. No manual checklist is needed.
- Generation actions for volume, part and chapter pages now live only in the middle section headers; the duplicate AI-generation block was removed from the right inspector. Model routing, prompt layers and asset references remain there.
- The generation sheet explains task-specific context and directory adoption; directory tasks no longer claim that all three outlines are injected.

## [0.1.15] - 2026-11-29

### Changed

- The right-hand prompt-layer rows now use only the volume, part or chapter title itself; the redundant “卷 ·”, “篇 ·” and “章 ·” prefixes were removed. No other inspector layout or interaction changed.

## [0.1.14] - 2026-11-29

### Changed

- Volume, part and chapter prompts moved out of the centre editor tabs and into the right-hand inspector. The layer list now expands in place, with one layer open at a time and the current layer expanded by default.
- Every expanded prompt layer is editable, carries its own asset-reference insert menu and a compact variable hint. Global remains the editable top layer on volume, part and chapter pages; the project page keeps the global prompt in the centre editor.
- The centre editor now keeps only 正文 / 章大纲 for chapters and a single outline editor for volumes and parts.

## [0.1.13] - 2026-11-29

### Added

- Two project-level numbering modes. **统一编号** keeps volume, part and chapter counters independent and continuous across the whole book; **分层编号** keeps volume numbers continuous while restarting parts inside each volume and chapters inside each part.
- Every volume, part and chapter has an independent “计入序号” switch. Excluding an item removes numbering from its whole subtree and skips it in the counters; re-including it restores the numbering immediately.
- The sidebar’s “全书设定” row now reports volume, part and chapter counts together.

### Changed

- New projects default to 分层编号, and new volumes, parts and chapters leave the title field empty; the app renders “第N卷 / 第N篇 / 第N章” from the numbering result instead of baking numbers into titles.
- Sidebar rows, editor headers, inspector subtitles, tab titles, generation targets and prompt variables now all read the same numbering result. `volume.displayTitle`, `part.displayTitle`, `chapter.displayTitle` were added, and `.index` is empty for excluded items.
- `project.json` now writes `schemaVersion: 3` with `numberingMode` and per-item `isNumbered`. Legacy packages load with 分层编号 and every item numbered; existing titles are never rewritten.

### Fixed

- Volume, part and chapter numbers no longer drift apart when a subtitle, part or unnumbered segment sits between them.

## [0.1.12] - 2026-11-29

### Fixed

- Chapter rows in the sidebar now indent under their part row. Previously the chapter icon and title could sit ahead of the part row, making the volume → part → chapter hierarchy look flat.

## [0.1.11] - 2026-11-29

### Added

- **篇** layer between volume and chapter. A part now has its own title, outline, prompt, model profile and chapter list, and its outline/prompt joins the layered prompt before the chapter layer. Chapter numbering and previous-chapter context stay continuous across parts in the same volume.
- Volume and part rows in the sidebar can each be collapsed/expanded independently with a disclosure arrow. The existing section-level “全部收起 / 全部展开” behavior remains. Both levels are expanded by default.
- Part-level generation targets: “生成篇大纲” and “生成本篇章节目录”. Chapter-list generation moved from the volume page to the part page; the volume page keeps only “生成卷大纲”.
- Model routing accepts a part override: task template → chapter → part → volume → project → app default.
- Legacy `.udaink` packages are migrated on load: chapters stored directly under a volume are wrapped into a generated “第1篇” without changing titles, order or content. Saving writes `schemaVersion: 2`; original chapter files remain at their old paths.

### Changed

- New projects, new volumes and new parts now create the full `volume → part → chapter` structure: a new volume gets “第1篇” and “第1章”; a new part gets a chapter numbered after all existing chapters in that volume.
- Task templates grew from seven to eight with the new “篇大纲” default. Existing projects receive the missing template automatically on load; an untouched old “章节目录” default is upgraded from volume-level to part-level wording. Completely custom prompts are left alone.

## [0.1.10] - 2026-11-29

### Added

- Sidebar groups can now be collapsed individually by clicking their section title (设定 / 提示词资产 / 正文 / 演绎室). A “全部收起 / 全部展开” control at the top toggles every group at once, so long chapter and asset lists no longer push sections off-screen. Each group remembers its state while the sidebar is open; all groups start expanded.

## [0.1.9] - 2026-11-29

### Changed

- New projects now start with “第1卷” and “第1章” (Arabic numerals), matching the names produced by “新建卷 / 新建章节”. Existing projects are left untouched; their titles are never silently rewritten.
- The project sidebar is reorganized and relabeled: “作品” → “设定”, “卷与章” → “正文”, and “提示词资产” now sits between them (设定 → 提示词资产 → 正文 → 演绎室). The denser inline-status row layout is unchanged.

## [0.1.8] - 2026-11-29

### Added

- **删除当前项目** in the project “更多” menu, next to “关闭当前项目”. A confirmation dialog explains that the whole `.udaink` package moves to the macOS Trash, the project is closed and removed from the recent-project list. Cloud backups are not deleted; the project can be restored from the Trash.

## [0.1.7] - 2026-11-29

### Changed

- The project sidebar is denser. Secondary labels — project counts, task-template counts, volume chapter counts, chapter draft/word status, asset type/word count and rehearsal-session counts — now sit at the trailing edge of the same row instead of on a second line. Row padding and row spacing were reduced; long titles truncate first so the status stays visible.

## [0.1.6] - 2026-11-29

### Changed

- The recovery-key email now defaults to **系统邮件客户端**. Clicking send opens a draft in the macOS default mail app with recipient, subject, body, `.txt` key and QR PNG already filled in; the app never sends automatically. The first key generation does not open a draft unless the user clicks send.
- Added **SMTP 直发** as an explicit alternative. SMTP settings now prefill server, port, encryption, account and recipient from the sender email domain for QQ, 163, 126, Gmail, Outlook and iCloud; normally only the password / authorization code has to be typed. Unknown domains clear the previous provider’s auto-filled values so a QQ default is not silently reused.
- System-client and SMTP sending share the same recovery-key message content. The system-client path only requires a recipient; SMTP still requires a complete server configuration and keeps the first-key auto-send behavior.
- System-mail drafts write attachments to a private temporary directory (`0700`, files `0600`) and remove old draft directories automatically.

### Notes

- The macOS test environment had no Mail account configured, so the system-client path was verified up to launching Mail and its “添加账户” prompt; the final draft window and attachment display still need verification on a Mac with a configured mail account.

## [0.1.5] - 2026-11-29

### Added

- Optional encrypted backup and restore. A single destination can be a local folder synced by a cloud client (Nutstore, OneDrive, iCloud Drive, etc.) or a generic WebDAV server. Nutstore is a preset, not a hard-coded integration.
- Backup packages are application-specific `.udainkbackup` envelopes: `ditto` zip of the complete `.udaink` package, encrypted with AES-256-GCM using a global recovery key. Cloud providers never receive a plaintext project archive.
- Manual “备份” from the toolbar / File menu / `⌘⇧B`, plus one automatic backup when the app launches and restores its most recent project. Other projects opened during the same run are not auto-backed up.
- Restore list is scoped to the currently open project. The default mode creates a new copy in `~/Documents/UDaInk`; “覆盖当前项目” is an explicit advanced action that first creates a safety backup and rolls back on failure.
- Each project keeps the most recent 30 app-created backups by default; older app-created backups are pruned after a successful upload.
- Global recovery key stored in the macOS Keychain. Export as selectable text, `.txt`, or QR PNG; import from another machine.
- In-app SMTP sender for the recovery key email (body + `.txt` + QR PNG attachments). The first key generation sends once automatically when SMTP is configured; later sends are manual. Passwords are kept in Keychain and passed to curl through a temporary `0600` config, not process arguments.
- Settings → 备份与同步: destination switcher, Nutstore WebDAV preset, connection test, startup auto-backup toggle, retention count, recovery-key import/export, SMTP configuration and a restore entry.
- Tests for AES-GCM round-trip and wrong-key failure, zip/unzip, local provider retention, new-copy and overwrite restore, WebDAV XML parsing, WebDAV HTTP stub round-trip, legacy settings decoding and MIME attachments.

### Security

- Backup contents are never uploaded unencrypted. Recovery keys, WebDAV passwords and SMTP passwords use the Keychain service `com.udalink.udainkprompt.backup`.
- Backup is one-way by design: there is no automatic two-way sync and no automatic cloud-to-local overwrite. Cloud changes are listed and restored only on explicit user action.

### Notes

- The WebDAV implementation was verified against a local HTTP stub and XML fixtures; a real Nutstore account and a real SMTP mailbox were not available in this build environment. The first real connection may still require service-specific WebDAV/SMTP settings.
- Backup covers project content only (volumes, chapters, assets, prompts, rehearsal rooms). Model routing, API keys and app settings are intentionally excluded.

## [0.1.4] - 2026-11-29

### Fixed

- Deleting a prompt asset (or a chapter / volume / session) that is currently open now closes its tab through the normal tab-closing path and selects an adjacent tab. The tab bar no longer remains with an invalid selection while the editor shows “没有打开的标签”, which previously made the workbench look collapsed.
- Fast typing in the asset content editor no longer gets overwritten by a lagging SwiftUI binding while the `NSTextView` is first responder. The editor now treats its live text view as authoritative during editing, and each asset opens with its own editor identity so switching assets cannot reuse the previous text state.

## [0.1.3] - 2026-11-29

### Added

- The welcome screen recent-project list now supports per-entry removal by hovering and a “全部清除” action with a confirmation dialog. Both actions only remove recent records; project files on disk are never deleted. An empty recent list shows a dedicated placeholder.

## [0.1.2] - 2026-11-29

### Changed

- New projects are created under `~/Documents/UDaInk` by default. The folder is created automatically, and the New Project and Open Project panels start there. Existing project locations are not migrated.

## [0.1.1] - 2026-11-28

### Fixed

- Chapter prose and outline generation now automatically includes the volume outline, current chapter outline, previous chapter tail and title-matched assets. The model is explicitly told not to stop and ask for material that is already present.
- Switching a chapter between 正文 / 章大纲 / 章提示词 (or a volume between 卷大纲 / 卷提示词) no longer writes edits back to the previously selected field; each tab edits its own binding.
- Test runs no longer rewrite the checked-in `Examples/DemoXianxia.udaink` fixture; example-building and AppState tests now work on temporary copies.

## [0.1.0] - 2026-11-28

### Added

- Native SwiftUI three-column workbench: project tree, tabbed editor, context inspector.
- Free-form prompt asset library with AI drafting, manual editing, freeze/unfreeze, version snapshots and restore.
- `{{asset:title-or-id}}` reference resolution and template variables such as `{{book.title}}`, `{{chapter.outline}}`, `{{previous.chapter.tail}}` and `{{user.input}}`.
- Layered prompt composition: global → volume → chapter → task template, each layer toggleable.
- Seven editable task templates: asset draft, volume outline, chapter catalog, chapter outline, prose, character turn and director scene.
- OpenAI-compatible provider and model profiles with Keychain-backed API keys.
- Hierarchical model routing: task → chapter → volume → project → app default.
- Multi-model parallel generation and side-by-side adoption.
- Rehearsal room with a director model and per-character models; transcript can be appended to a chapter.
- Plain-text `.udaink` project package (JSON metadata + Markdown content), autosave and recent projects.
- macOS app bundle script, app icon, `.udaink` document type declaration.
- Unit and integration tests for composition, asset locking, model resolution, storage, SSE parsing and AppState flows.
- Chinese and English documentation, MIT license, CI workflow and example project.
