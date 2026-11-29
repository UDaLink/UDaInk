# Contributing to UDaInkPrompt

Thanks for helping. This project is early, so small, focused pull requests are more useful than large rewrites.

## Development setup

```bash
git clone <your-fork>
cd UDaInkPrompt
swift build
swift test
make run
```

Requirements: macOS 14+, Xcode 16+, Swift 5.9+.

The app is a Swift Package with four targets. Open `Package.swift` in Xcode if you prefer the IDE. `make run` bundles and launches a debug `.app`.

## Before you open a PR

1. Run `swift test` and make sure all non-live tests pass.
2. Run `make app` to confirm the app still bundles.
3. Keep the change scoped: one behavior, bug or refactor per PR.
4. Update tests and docs when behavior or file format changes.
5. Never commit API keys, `settings.json`, local `.udaink` projects or personal manuscripts.

## Design rules that must not regress

- **Frozen assets are read-only inside the app.** Any adoption path must refuse to overwrite an asset with `isFrozen == true`; unlocking is always explicit.
- **Assets are referenced, not re-generated.** `{{asset:...}}` resolves at composition time as an immutable block. Do not “helpfully” rewrite referenced content.
- **Prompts are user-owned.** Templates are starting points. Do not add a fixed wizard that cannot be bypassed or edited.
- **Layering stays visible.** Global, volume, chapter and task layers must remain independently toggleable.
- **Model selection stays hierarchical.** Task → chapter → volume → project → app default. New features should use this resolver rather than inventing a second path.
- **Project files stay plain text.** Metadata in JSON, long text in Markdown. No private binary blobs in `.udaink`.

## Code style

- Swift 5.9+, no third-party runtime dependencies unless discussed first.
- Domain logic belongs in `UDaInkPromptCore`; networking and Keychain in `UDaInkPromptAI`; SwiftUI in `UDaInkPromptUI`.
- Keep public types and methods documented with `///` where the intent is not obvious.
- Prefer small, testable value types and pure functions for prompt composition.
- UI copy is Simplified Chinese for now; keep new strings consistent with the existing tone.
- No force-unwraps in new production code. Use `try?`, optionals or explicit errors.

## Tests

```bash
swift test
```

Live model tests are skipped unless you provide a key:

```bash
UDAIN_LIVE_API_KEY="sk-..." swift test --filter UDaLiveDeepSeekTests
```

The key is read from the environment and is never written into the repository. Do not run live tests in CI with a real key.

## Commit messages

Conventional Commits are preferred:

```text
feat: add per-character model routing
fix: keep frozen assets read-only during adoption
docs: document the .udaink schema
```

## Pull request checklist

- [ ] Tests added or updated
- [ ] `swift test` passes locally
- [ ] `make app` succeeds
- [ ] Docs updated if needed
- [ ] No secrets or private data included
- [ ] Prompt-asset and model-routing invariants preserved

## Reporting bugs

Include macOS version, Xcode/Swift version, steps to reproduce, expected result and actual result. Redact API keys, project content and file paths containing personal information.
