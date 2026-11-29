# Architecture

UDaInkPrompt is a Swift Package with a pure domain core, a thin AI layer, a SwiftUI presentation layer and a small app shell. The goal is to keep prompt semantics testable without launching a window, and to keep storage readable without the app.

## Module graph

```text
UDaInkPromptApp
└── UDaInkPromptUI (SwiftUI, AppState)
    ├── UDaInkPromptAI (network, Keychain, generation, roleplay)
    │   └── UDaInkPromptCore
    └── UDaInkPromptCore (models, composition, routing, storage)
```

`UDaInkPromptCore` has no AppKit, SwiftUI or network dependency. `UDaInkPromptAI` adds URLSession and Security.framework. `UDaInkPromptUI` owns observable state and views; `UDaInkPromptApp` owns the application lifecycle and menu commands.

## Domain model

| Type | Role |
| --- | --- |
| `UDaProject` | Book metadata, global prompt, task templates, volumes, default model |
| `UDaVolume` | Volume outline, volume prompt, optional model override, parts |
| `UDaPart` | Part outline, part prompt, optional model override, chapters |
| `UDaChapter` | Outline, prompt, content, status, optional model override |
| `UDaAsset` | Free-form setting block, category, optional character profile, freeze state, versions |
| `UDaTaskTemplate` | One editable prompt template per generation task, optional model override |
| `UDaRoleplaySession` | Scene, director model, participating characters, transcript |
| `UDaProviderConfig` / `UDaModelProfile` | OpenAI-compatible endpoint and model parameters |
| `UDaProjectDocument` | Project + assets + sessions + package URL |

Assets are intentionally not typed as “realms” or “characters” with fixed fields. `kind` distinguishes text versus character because characters participate in the rehearsal room; everything else is content. This is what makes a realm system, a sword manual, a timeline or a family tree all first-class prompt assets.

## Key flows

### Opening a project

`UDaProjectStore.load(from:)` reads `project.json`, then joins metadata with Markdown files by stable UUIDs. `UDaAppState.openProject(at:)` swaps the document, resets tabs and remembers the path. The package is the source of truth; there is no separate database.

### Composing a prompt

`UDaAppState.composition(for:instruction:)` builds a `UDaPromptContext` from the current project, optional volume/part/chapter, previous chapter tail, all assets and the user instruction. `UDaPromptComposer.compose(...)` then:

1. Renders global, volume, part and chapter layers independently, in that order.
2. Resolves `{{asset:...}}` in place into standalone blocks and records missing references.
3. Renders variables such as `{{book.title}}`, `{{chapter.outline}}` and `{{previous.chapter.tail}}`.
4. Asks `UDaTaskContextBuilder` for automatic task context: volume outline, part outline, chapter outline, previous chapter tail, and title-matched assets. This block is placed before the task template.
5. Places the task template in the user prompt with the rendered context.

Frozen state does not alter composition text; freezing is a write-protection invariant, not a different rendering mode.

### Routing a model

`UDaModelResolver.resolve(template:chapter:part:volume:project:appDefault:)` walks:

```text
task template → chapter → part → volume → project → app default
```

The first non-nil model profile wins. The generation sheet exposes both the resolved model and the source of that resolution. Per-character models are resolved separately by `UDaRoleplayEngine`.

### Generating and adopting

`UDaGenerationService.run(...)` resolves the provider and key, builds an OpenAI-compatible request, and either returns a full string or yields a stream. For parallel comparison, the UI keeps one result slot per model.

Adoption is deliberately centralized in `UDaAppState.adoptGeneration(text:context:mode:)`:

- new asset → append an asset,
- existing asset → reject if frozen, otherwise replace,
- volume outline / chapter catalog / chapter outline / chapter content → replace or append,
- chapter catalog output → parsed into chapters with titles and summaries.

Keeping adoption in one place makes the frozen-asset invariant testable and prevents UI code from writing around it.

### Rehearsal room

`UDaRoleplayEngine` decides the next speaker: director first, then characters in order, then director again. It builds the character or director prompt from the task template, scene, character persona and transcript. `UDaAppState.runRoleplayStep` performs one network call and appends the result; a full round repeats until every participant has spoken once.

## Design decisions

**Prompt assets over schema editors.** A structured realm table would be easier to validate but harder to extend to sects, bloodlines, artifacts and timelines. Free text plus references keeps the system open-ended. A structured editor can be added later as an optional asset view without changing storage.

**Plain text over a database.** JSON + Markdown makes projects diffable, portable, recoverable and usable with Git. The cost is more filesystem I/O and a stricter need for stable IDs.

**One OpenAI-compatible client.** Providers differ, but most expose `/chat/completions`. A single client with endpoint normalization, SSE parsing and model listing covers DeepSeek, OpenAI, Ollama and self-hosted gateways. Native provider SDKs are intentionally out of scope for the initial release.

**Non-linear UI.** Tabs and a persistent project tree avoid a wizard state machine. `UDaAppState` is the single mutation point, which keeps autosave and undoable future features tractable.

## Extension points

- `UDaTaskKind` and `UDaTaskDefaults`: add a new generation task without touching the UI switch everywhere, if the target maps to an existing editor.
- `UDaPromptComposer`: add variables or a new reference syntax, with tests.
- `UDaProjectStore`: add schema migration while keeping `schemaVersion`.
- `UDaGenerationService`: add provider-specific auth or streaming adapters behind the same protocol.
- `UDaAppState`: add commands, undo/redo or batch operations at the mutation boundary.

## Testing strategy

- **Core tests** cover asset freeze/version semantics, prompt layer order and asset resolution, model fallback, catalog parsing, package round-trips and the example builder.
- **AI tests** cover endpoint normalization, SSE parsing, roleplay prompt construction and optional live DeepSeek calls.
- **UI-layer tests** instantiate `UDaAppState` headlessly and verify open → compose → adopt → frozen-asset rejection, without launching a window.

Live tests are gated by `UDAIN_LIVE_API_KEY`. CI never receives a real key.

## Tradeoffs and future work

The current design favors clarity over scale. Whole documents are held in memory, saves rewrite the package, and there is no incremental persistence. For books of a few hundred thousand characters this is comfortable; for multi-million-character series, a future version should batch writes and add lazy asset loading. Similarly, the rehearsal engine is turn-based and synchronous; concurrent character calls would need a transcript merge policy first.
