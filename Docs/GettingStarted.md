# Getting Started

This guide takes you from a fresh clone to a first generated chapter in about ten minutes.

## 1. Build and launch

Requirements: macOS 14+, Xcode 16+ (Swift 5.9+ toolchain).

```bash
git clone https://github.com/UDaLink/UDaInk.git UDaInkPrompt
cd UDaInkPrompt
make run
```

Or open `Package.swift` in Xcode and run the `UDaInkPrompt` scheme.

The build script creates an ad-hoc signed app at `build/UDaInkPrompt.app`. It is not notarized. If macOS blocks a downloaded copy, right-click the app and choose **Open**, or remove the quarantine attribute:

```bash
xattr -dr com.apple.quarantine build/UDaInkPrompt.app
```

## 2. Configure one model

Open **Settings** (`⌘,`), then:

1. Pick a provider preset: **DeepSeek**, **OpenAI**, **Ollama local**, or **Blank custom**.
2. Set the base URL. It should normally end in `/v1`, for example:
   - DeepSeek: `https://api.deepseek.com/v1`
   - OpenAI: `https://api.openai.com/v1`
   - Ollama: `http://localhost:11434/v1`
3. Save the API key. It goes to the macOS Keychain under `com.udalink.udainkprompt.keys`, scoped by provider ID. It is never written into a project or the repository. Local providers such as Ollama may not require one.
4. Add a model profile: display name, model ID (for example `deepseek-flash`), temperature and max output.
5. Use **Test connection** to list models from the provider, then mark one profile as the app default.

If a model ID is not listed by the provider, type it manually. Model IDs are provider-specific; the app does not hardcode a catalog beyond the initial presets.

## 3. Create a project

On the welcome screen choose **New project** (新建作品). Set title, author and genre. New projects default to `~/Documents/UDaInk` (the folder is created if needed); choose another location if you prefer. Existing projects stay where they already are. A `.udaink` package is created with:

- one volume, one part and one chapter,
- a global prompt,
- nine task templates.

Templates are starting points. Edit them freely under **Task templates** (任务模板).

## 4. Establish a prompt asset

Open **Project → Generate world asset** (生成世界观资产), or **Add asset** (手动新建资产).

For a cultivation novel, create a `境界体系` asset. Ask the model for something concrete and stable, for example:

```text
为本作设计修炼境界，由低到高，包含名称、突破条件、战力特征与寿元。
要求：越级战斗困难，最多允许主角借剑阵越一小阶。
```

Review the text. When it is right:

1. Click **Freeze** (固化). The current body becomes a version snapshot.
2. Any generation that contains `{{asset:境界体系}}` now receives that block verbatim.
3. Inside the app, adoption into this asset is refused until you explicitly unlock it.

This is the core workflow: generate → review → freeze → reference. A realm system is not a separate database table; it is a prompt asset you control.

## 5. Reference it everywhere

In the global prompt, a volume, part or chapter prompt, or a task template, write:

```text
必须遵守{{asset:境界体系}}，不得擅自增加或删除境界。
```

The inspector shows how many references the current content has and offers **Insert asset reference** (插入资产引用). You can insert a reference from any editor, including after later chapters already exist.

## 6. Outline and draft

Typical first pass, all optional and repeatable in any order:

1. Generate a **volume outline** from the volume editor.
2. Generate a **chapter catalog** from that volume. Output format is `序号|标题|梗概`.
3. Generate **chapter outlines** for selected chapters.
4. Generate **prose** from a chapter editor.

Chapter tasks automatically include the volume outline, the current chapter outline and the previous chapter tail. Character and setting assets whose titles appear in the outline are injected automatically. The generation sheet lets you:

- toggle global / volume / chapter layers,
- choose one or several models,
- add an instruction such as `本章约 3000 字，节奏加快，结尾留钩子`,
- compare outputs side by side and adopt with **replace** or **append**.

You are never forced to finish volume A before editing chapter 1 of volume B. The project tree and tabs stay available.

## 7. Try the rehearsal room

Open **Rehearsal room** (演绎室) and add two character assets. Each character card can bind its own model. The director uses the **Director model** (总控模型), or falls back to the default.

Press **Next step** (下一步). The director narrates, then each character speaks in turn using their bound model. The transcript can be appended to a chapter as material, not as final prose.

## 8. Open the example

`Examples/DemoXianxia.udaink` is a synthetic xianxia project with two volumes, four parts, twelve chapters, seven prompt assets and one rehearsal session. It opens from the welcome screen or:

```bash
open Examples/DemoXianxia.udaink
```

It is a normal folder. You can inspect every file in Finder or a text editor.

## Troubleshooting

**401 / invalid API key**

Check the base URL ends in `/v1` and the key belongs to that provider. Save the key again in Settings.

**No models in the generation sheet**

Add at least one model profile in Settings. The app default and per-scope overrides all resolve through that catalog.

**Keychain prompt after rebuilding**

Ad-hoc signatures change when the binary is rebuilt, so macOS may ask again. Choose **Always Allow** for local development.

**App opens a blank window**

Make sure the recent project still exists at its recorded path. Close the project and open another `.udaink`.

**Tests**

`swift test` skips live network tests by default. To run them:

```bash
UDAIN_LIVE_API_KEY="sk-..." swift test --filter UDaLiveDeepSeekTests
```

Never commit that key.
