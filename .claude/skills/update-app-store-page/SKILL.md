---
name: update-app-store-page
description: Use when the Prey iOS app's App Store page needs work - new or outdated screenshots, What's New, description, App Review notes, attaching a TestFlight build, answering an App Review rejection, or checking whether a version is live. Also before reading anything from the App Store Connect API.
---

# Update the App Store page

`ship-release` builds and uploads. This skill does the store page around that build. The user always submits for review.

## Credentials: this repo is public

- **Read App Store Connect only with `asc.py`.** Some API fields hold secrets (the server notifications URL has a token; the review details have the demo login). Never print a raw response, and never write a one-off API script. If a command is missing, add it to `asc.py`, print through `out()`, and name each field you print.
- Never `cat`, copy or ask for the `.p8`. It stays in `~/.appstoreconnect/private_keys/` (`chmod 600`), and the Issuer ID in `~/.appstoreconnect/issuer_id`. Neither goes in the repo, a commit, a PR or a memory.
- **Asked for a secret?** Don't fetch it. Say where it is so the user copies it: the notifications URL is in App Information → App Store Server Notifications. They share it through a password manager, not chat or email.
- The demo login has its own fields in App Review Information. Only the user edits them; never put it in the review notes.
- No key? The user creates a Team key with the App Manager role (Users and Access → Integrations → App Store Connect API) and moves it there.
- **If a secret shows up in the session, say so immediately**, without repeating it, and tell the user how to replace it: revoke the key, or change the token in the Panel backend and in App Store Connect together.

## Steps

`A=.claude/skills/update-app-store-page/asc.py`. `prepare`, `texts` and `images` only preview; show the preview, get the user's OK, then repeat with `--apply`.

1. **Read the page:** `python3 $A status`. Compare every text with what the app does now. Old review notes that contradict the app cause rejections.
2. **Rejected before?** Ask for Apple's message. Check each point in the code and in `status`, tell the user what is still at risk, and draft the reply. The user sends it.
3. **Version:** `python3 $A prepare 2.4.0 1`. Apple allows one open version, so a rejected one is renamed. With no open version, the user creates it in App Store Connect.
4. **Images:** look at the current ones. If any screen changed, run `python3 .claude/skills/update-app-store-page/make_images.py ~/Downloads/prey-app-store-2.4.0` (about 3 minutes, run it in the background). Look at all 24 before uploading. Captions are in `captions.json`.
   Then `python3 $A images <folder> ~/Downloads/prey-app-store-backup-2.4.0`. It backs up the old images, uploads, waits for Apple, and then deletes the old ones. Apple allows 10 per set, so if both don't fit, it deletes some backed-up ones first.
5. **Texts:** draft them following **Copy & Tone** in `AGENTS.md`, and get the user's OK on the exact words. Save them outside the repo as `whatsNew.en-US.txt`, `whatsNew.es-ES.txt`, `description.<locale>.txt` or `review-notes.txt`, then `python3 $A texts <folder>`.
6. **Hand over to the user:** TestFlight smoke test, automatic or manual release, demo account still on the free plan with no device linked, submit.
7. **After approval:** `python3 $A live 2.4.0`. `ship-release` normally merges before uploading. When the user chose to hold the code until the release, this must pass before pushing, even if they say it is live.
8. **Update the docs:** fix this skill, `ship-release`, `AGENTS.md` or `README.md` if a step was different this time, and save the release status in memory. No IDs or credentials.

Before committing, and again before pushing, these must print nothing:

```bash
P='token=[A-Za-z0-9]{16}|BEGIN [A-Z ]*PRIVATE KEY|issuer.{0,5}[0-9a-f]{8}-|AuthKey_[A-Z0-9]{10}'
git diff --cached | grep -E '^\+' | grep -nEi "$P"
git log -p origin/master..HEAD | grep -E '^\+' | grep -nEi "$P"
```

## Common problems

| Problem | What to do |
|---|---|
| "no version can be edited" | It is `WAITING_FOR_REVIEW` or `IN_REVIEW`. Changing it means removing it from review: the user decides |
| `make_images.py` says a file changed | The app's code moved. Update the text it looks for |
| A purchase test on TestFlight | It is free (sandbox) but activates Starter for real. Never with the demo account |
| Purchase tests hang on the iOS 26.5 simulator | Run them on iOS 18 |
