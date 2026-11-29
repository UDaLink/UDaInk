# Security Policy

## Supported versions

UDaInkPrompt is at v1.0.0. Security fixes target the `main` branch.

## Secrets and API keys

- API keys are stored in the macOS Keychain under the service `com.udalink.udainkprompt.keys`, scoped by provider UUID.
- The global backup recovery key, WebDAV password and SMTP password are stored in the Keychain under `com.udalink.udainkprompt.backup`.
- Keys and passwords are never written into `.udaink` projects, `settings.json`, logs or the repository. SMTP uses a temporary `0600` curl config file that is deleted after sending. The system-mail draft path writes attachments to a private temporary directory (`0700` directory, `0600` files) and removes stale draft directories automatically; the recovery-key `.txt` remains readable by the mail client long enough to attach it.
- If you paste a key into an issue, consider it compromised and rotate it immediately.
- The maintainers will never ask for your API key.

## Project privacy

A `.udaink` package contains the full manuscript and prompts. Treat it like any private document:

- Do not attach a real project to a public issue. Reduce it to a minimal synthetic example.
- If you publish a project, review the text and prompts first.
- The app has no automatic two-way cloud sync. If you configure a backup destination, an encrypted `.udainkbackup` (AES-256-GCM) is uploaded there; a plaintext project archive is never uploaded. Backup is one-way, and cloud content is only downloaded when you explicitly restore a listed backup.
- Project content is otherwise sent only to the model endpoint you configure.
- Recovery-key email delivers the key to the fixed recipient you configure. Treat that mailbox as a secret store: anyone with the email and one of your backups can decrypt the backup. Rotate the key by generating a new one only after accepting that older backups will no longer decrypt.

## Reporting a vulnerability

Please use GitHub’s **Report a vulnerability** / Security Advisory flow on this repository instead of a public issue. Include:

- affected version and macOS version,
- reproduction steps,
- impact (for example, key disclosure, path traversal, unexpected file write),
- a minimal proof of concept with no real keys or private manuscript text.

We aim to acknowledge reports within seven days. Please do not publicly disclose the issue before a fix or coordinated disclosure date.
