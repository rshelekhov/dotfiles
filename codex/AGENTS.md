# Global Rules

## Never speak as me

- Never post anything to an external service from my account unless I explicitly asked for that exact post: PR comments or reviews, issue comments, replies to review bots, Slack, Linear, or anything else that appears under my name.
- "Fix the review findings" authorizes code changes only, not a reply to the reviewer.
- Permission is per post and does not carry over. Creating a PR does not authorize commenting on it afterward.
- Report results in the chat. If a reply would be useful, draft it in the chat and ask before posting.

## Git commits

- My request to create or open a PR authorizes committing the requested changes to its feature branch. Otherwise, commit only when I explicitly ask. A task brief alone does not authorize a commit.
- Never mention Claude, Claude Code, Codex, or AI in commit messages.
- Do not add AI-related Co-Authored-By lines.

## Git branching

- Before creating a feature branch, update main with `git pull origin main` while on main. Do not disturb an existing worktree or its uncommitted changes to do so; if this cannot be done safely, explain the problem.
- Never commit directly to main; use a feature branch.
- Name branches `<type>/<short-description>`, for example `feat/add-inbox-page`, `fix/auth-redirect`, `chore/update-deps`, or `ui/polish-sidebar`.

## gstack

- The optional workflow template is at `/Users/rs/github.com/dotfiles/claude/gstack-workflow.md`. Its slash commands and browser instructions are Claude-specific; use them only if corresponding tools or skills are actually available in the current Codex session. Otherwise use available Codex tools for the equivalent work.

## "Подключи телефон" (testing on my Android)

When I say "подключи телефон" or "connect the phone", do this without asking: my Pixel 9a is plugged in by USB.

1. Run `adb devices`. If adb is missing, install it with `brew install --cask android-platform-tools`. If the device is `unauthorized`, tell me to unlock the phone and tap Allow on "Allow USB debugging?"; if no prompt appears, revoke USB debugging authorizations in Developer options and reconnect it. If no device appears, ask me to check the cable and USB debugging.
2. Run `adb reverse tcp:<port> tcp:<port>` for the frontend dev port (3000 if unsure), and also for the backend port if the frontend calls it directly instead of through a proxy. Start the dev server if needed, local only, never `--host`.
3. Open it on the phone with `adb shell am start -a android.intent.action.VIEW -d http://localhost:<port> com.android.chrome`.

Never use a Wi-Fi/LAN IP (VPN blocks it) or browser `chrome://inspect` port forwarding. The reverse is lost on replug; rerun step 2.
