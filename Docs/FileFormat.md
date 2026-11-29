# Project File Format (`.udaink`)

A `.udaink` project is a **directory package**, not a single archive. It contains JSON metadata and Markdown text. Every UUID is a real directory or file name; renaming or deleting one can break references.

## Layout

```text
Book.udaink/
├── project.json                              # structure, metadata, assets index, task templates
├── prompts/
│   └── global.md                             # project global prompt
├── assets/
│   └── <asset-uuid>/
│       ├── content.md                        # current asset body
│       └── versions/
│           └── <version-uuid>.md             # frozen snapshots
├── volumes/
│   └── <volume-uuid>/
│       ├── outline.md
│       ├── prompt.md
│       ├── parts/
│       │   └── <part-uuid>/
│       │       ├── outline.md
│       │       ├── prompt.md
│       │       └── summary.md
│       └── chapters/
│           └── <chapter-uuid>/
│               ├── outline.md
│               ├── prompt.md
│               ├── summary.md
│               └── content.md
└── sessions/
    └── <session-uuid>.json                   # rehearsal room transcript
```

Unknown files inside the package are ignored on load and preserved on save unless they collide with known paths. Do not store large binaries inside a project.

## `project.json`

Top-level fields:

| Field | Type | Notes |
| --- | --- | --- |
| `schemaVersion` | Int | `3` adds numbering settings. Legacy `1` and `2` packages are upgraded in memory on load. |
| `id` | UUID | Project identity |
| `title`, `author`, `genre` | String | Display metadata |
| `createdAt`, `updatedAt` | ISO-8601 string | UTC |
| `defaultModelProfileID` | UUID? | Optional project model override |
| `volumes` | Array | Ordered volume metadata |
| `numberingMode` | String | `unified` or `hierarchical`; defaults to `hierarchical` when absent |
| `assets` | Array | Ordered asset metadata |
| `taskTemplates` | Array | Editable prompt templates |

A volume entry:

```json
{
  "id": "61839736-870B-4BD8-9279-A26FB20137DC",
  "title": "",
  "isNumbered": true,
  "modelProfileID": null,
  "parts": [
    {
      "id": "6D9A2E45-7A1B-4C22-8C6B-79E8E02D33A1",
      "title": "",
      "isNumbered": true,
      "modelProfileID": null,
      "chapters": [
        {
          "id": "3CBBFD49-8599-4F14-B7EF-36D361E3AEBA",
          "title": "山门风雪",
          "isNumbered": true,
          "status": "done",
          "modelProfileID": null,
          "updatedAt": "2026-11-28T13:54:49Z"
        }
      ]
    }
  ]
}
```

A part can be empty when a volume has just been created or when a chapter list was intentionally cleared. Chapter `status` is one of `draft`, `outlining`, `writing`, `done`.

`isNumbered` controls whether an item participates in automatic numbering. When a volume or part is excluded, its entire subtree is excluded and its counters are skipped. `numberingMode` chooses between three independent global counters (`unified`) and volume-continuous / part-local / chapter-local counters (`hierarchical`). Titles stay plain text; the `第N卷 / 第N篇 / 第N章` prefix is rendered by the app.

Legacy `schemaVersion: 1` volumes store chapter metadata directly under `"chapters"` and no `"parts"`. On load, the app wraps all chapters of such a volume into a generated part with an empty title; the original chapter titles, order and files stay unchanged. Saving writes `schemaVersion: 3` with `"parts"`, omits the legacy `"chapters"` field, and fills `numberingMode: "hierarchical"` plus `isNumbered: true` when those fields are absent.

An asset entry:

```json
{
  "id": "59D9B9BE-787C-4600-B38E-A94397A48B79",
  "title": "境界体系",
  "category": "世界观",
  "kind": "text",
  "isFrozen": true,
  "versions": [
    {
      "id": "E2C07691-6109-4D43-95B2-FC74EB329098",
      "savedAt": "2026-11-28T13:54:49Z",
      "note": "示例设定，演示固化"
    }
  ],
  "createdAt": "2026-11-28T13:54:49Z",
  "updatedAt": "2026-11-28T13:54:49Z"
}
```

`kind` is `text` or `character`. A character asset additionally has:

```json
"character": {
  "displayName": "林惊鸿",
  "modelProfileID": "A1B2C3D4-E5F6-4A7B-8C9D-0E1F2A3B4C5D"
}
```

A task template entry:

```json
{
  "id": "94B42D2E-821D-4477-89CE-111C156C2A88",
  "kind": "prose",
  "name": "正文",
  "prompt": "根据卷大纲、篇大纲、本章大纲……约 {{user.input}} 字……",
  "modelProfileID": null
}
```

`kind` is one of `assetDraft`, `volumeOutline`, `partDirectory`, `partOutline`, `chapterCatalog`, `chapterOutline`, `prose`, `characterTurn`, `directorScene`. `partDirectory` generates the part list for a specific volume; `chapterCatalog` generates the chapter list for a specific part. The volume outline and part outline remain separate tasks.

Optional fields are omitted when nil; decoders treat absent optional fields as `nil`. Unknown JSON keys are ignored by `Codable`, but should not be relied on for data that must survive a save: the current writer emits only known fields.

## Markdown files

All long-form text is UTF-8 Markdown:

- `prompts/global.md` — global prompt, one layer.
- `volumes/<id>/outline.md`, `prompt.md`.
- `volumes/<id>/parts/<part-id>/outline.md`, `prompt.md`, `summary.md`.
- `volumes/<id>/chapters/<id>/outline.md`, `prompt.md`, `summary.md`, `content.md`. Chapter files stay keyed by the volume and chapter IDs, even when the chapter belongs to a part.
- `summary.md` holds the one-line directory summary for a part or chapter. It is independent from the outline, is not duplicated in `project.json`, and reads as an empty string when the file is absent. Legacy projects need no migration; a missing summary stays blank until edited.
- `assets/<id>/content.md`.
- `assets/<id>/versions/<version-id>.md`.

The app does not add front matter or rewrite Markdown structure. It reads and writes the entire file as a string. Empty files are legal.

## Session JSON

A rehearsal session stores:

```json
{
  "id": "79D68D59-C782-4B66-82F5-967CA0373089",
  "title": "山门夜谈",
  "scene": "青云山外门石灯下，雪未停。",
  "directorProfileID": null,
  "characterAssetIDs": ["91FC8970-…", "32E64B87-…"],
  "transcript": [
    {
      "id": "…",
      "kind": "director",
      "speakerName": "导演",
      "text": "雪落在石灯上。"
    }
  ],
  "createdAt": "2026-11-28T13:54:49Z",
  "updatedAt": "2026-11-28T13:54:49Z"
}
```

`kind` is `director` or `character`. A character entry may carry `characterAssetID`.

## Editing outside the app

You may edit Markdown and JSON in any text editor. Safety rules:

1. Keep UUID file and directory names unchanged. To change a display title, edit `project.json`.
2. Keep dates in ISO-8601 UTC (`YYYY-MM-DDTHH:MM:SSZ`).
3. Keep `isFrozen` consistent with your intent. Setting it to `false` manually is equivalent to unlocking; the app trusts the file.
4. Do not add a version entry without also adding its `.md` file; the loader will show an empty snapshot otherwise.
5. Save a backup or use Git before structural edits.

After external edits, close and reopen the project. The app rewrites the package on the next save, so unknown formatting in JSON will be normalized.

## Git usage

A `.udaink` package is deliberately diff-friendly. Recommended:

```gitignore
*.udaink/.DS_Store
```

Commit `project.json` and Markdown. Avoid committing API keys; they are never stored in the package. If a project contains private manuscripts, keep the repository private.

## Versioning and migration

`schemaVersion` is the migration anchor. Version `1` is the pre-part layout; version `2` adds `parts` and optional part outline/prompt files; version `3` adds `numberingMode` and `isNumbered`. The loader accepts all three versions. Versions `1` and `2` are upgraded in memory, and the next save writes version `3`. Before changing the schema again, add a migration and keep a fixture test for an old package.

## Compatibility notes

- URLs in `settings.json` and Keychain are app-level, not project-level. Moving a project between machines does not move model credentials.
- Model profile UUIDs in `project.json` may point to profiles that do not exist on another machine. The resolver then falls back down the hierarchy to the app default.
- `.udaink` is declared as `com.udalink.udaink-project`, conforming to `com.apple.package` and `public.folder`, with filename extension `udaink`.
