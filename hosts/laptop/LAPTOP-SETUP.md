# Applying the 2026-11-24 agent setup on the laptop (Arch Linux)

Steps 2-8 were applied on the laptop on 2026-11-26; what is still open is listed in step 9. Commands are for zsh/bash on the laptop unless marked.
No tokens, auth headers or machine-specific paths: set `REPOS` once and everything else uses `$HOME` and `$REPOS`.

```sh
export REPOS="$HOME/REPOS"   # the laptop's repo root; change if yours differs
```

## 0. Before you start

1. **On the desktop:** commit and push the csps-stratum snapshot changes (`strata/30-dev/ai/*`, `hosts/desktop/*`). The laptop gets the snapshot from git.
2. **On the laptop:** `git -C "$REPOS/csps-stratum" pull`.
3. Back up, never delete. Copy what you will edit:
   ```sh
   B="$HOME/agent-config-backup/$(date +%F_%H%M)"; mkdir -p "$B"
   cp -a ~/.claude/settings.json ~/.claude.json ~/.claude/CLAUDE.md ~/.claude/plugins/*.json "$B"/ 2>/dev/null
   cp -a ~/.gemini/config/config.json ~/.gemini/config/mcp_config.json ~/.gemini/antigravity-cli/settings.json "$B"/ 2>/dev/null
   cp -a ~/.config/git/ignore "$B"/gitignore 2>/dev/null
   ```
   Keep `$B` out of synced folders: `.claude.json` and `mcp_config.json` can hold auth headers.

## 1. What does not carry over from Windows

| Piece | Why | What to do on the laptop |
|---|---|---|
| Guard hook `guard-destructive.ps1` | Its path checks assume Windows drives; on Linux it would block every absolute path | Install the Python port instead (step 5, "Guard hook") |
| `hosts/desktop/ENV.md` | Windows 11 and PowerShell rules | Deploy `hosts/laptop/ENV.md` instead (step 3) |
| Roblox hooks and `Roblox_Studio` MCP | Roblox Studio does not run natively on Linux | Skip (recipe in step 7 for reference) |
| `horizon` MCP | Points to the Windows launcher | Skip unless the laptop has its own Horizon install |
| PowerShell permission rules | Harmless, but only fire if a PowerShell tool exists | Keep or drop |
| Antigravity terminal sandbox | The desktop check was for Windows 11 24H2+ | Check the Linux requirement on antigravity.google/docs/sandbox first |

## 2. Global git ignore

```sh
mkdir -p ~/.config/git
grep -qx '\*\*/.claude/settings.local.json' ~/.config/git/ignore 2>/dev/null || echo '**/.claude/settings.local.json' >> ~/.config/git/ignore
grep -qx 'HANDOFF.md' ~/.config/git/ignore 2>/dev/null || echo 'HANDOFF.md' >> ~/.config/git/ignore
git config --global core.excludesFile   # empty output means the default ~/.config/git/ignore is used
```

## 3. Shared rules (`~/.agents/RULES.md`) and environment (`~/.agents/ENV.md`)

The rules are split in two:

- `~/.agents/RULES.md` holds the OS-neutral rules (tool preferences, ownership, handoff, git, secrets, shared skills). It is the same file on both machines and is not in git: copy it from the desktop as is (scp), with no edits.
- `~/.agents/ENV.md` holds this machine's environment rules. It is deployed from csps-stratum's `hosts/laptop/ENV.md` (Arch Linux, KDE, zsh/bash). Edit the copy in csps-stratum, then deploy it again.

```sh
mkdir -p ~/.agents
# RULES.md: copy it from the desktop's ~/.agents/RULES.md (scp), unchanged
[ -e ~/.agents/ENV.md ] && cp -a ~/.agents/ENV.md "$B/ENV.md"
cp "$REPOS/csps-stratum/hosts/laptop/ENV.md" ~/.agents/ENV.md
```

Then wire both files into both agents:

```sh
grep -q '@~/.agents/RULES.md' ~/.claude/CLAUDE.md 2>/dev/null || printf '\n# Shared rules (Claude Code and Antigravity)\n@~/.agents/RULES.md\n' >> ~/.claude/CLAUDE.md
grep -q '@~/.agents/ENV.md' ~/.claude/CLAUDE.md || printf '@~/.agents/ENV.md\n' >> ~/.claude/CLAUDE.md
[ -e ~/.gemini/GEMINI.md ] && cp -a ~/.gemini/GEMINI.md "$B/GEMINI.md"
grep -q 'agents/ENV.md' ~/.gemini/GEMINI.md 2>/dev/null || printf '# Global rules for Antigravity\n\nThe shared rules for both agents live in ~/.agents/RULES.md, and this machine'"'"'s environment rules in ~/.agents/ENV.md. Both are included here:\n\n@[Shared rules](~/.agents/RULES.md)\n\n@[Environment](~/.agents/ENV.md)\n' > ~/.gemini/GEMINI.md
```

Check: in a fresh `claude` session, `/memory` lists both `~/.agents/RULES.md` and `~/.agents/ENV.md`, and the ENV.md heading reads "Environment: Arch Linux laptop".

## 4. Shared skills

```sh
mkdir -p ~/.agents/skills
# anti-slop-design: clone it if it is not there yet
[ -d ~/.agents/skills/anti-slop-design ] || git clone https://github.com/wwewtech/anti-slop-design ~/.agents/skills/anti-slop-design
# trello-use: copy ~/.agents/skills/trello-use from the desktop (scp -r)
# security-audit: same command as the desktop. -a codex puts it only in ~/.agents/skills (codex's global
# skills folder in this CLI); -y skips the prompts; telemetry off.
[ -d ~/.agents/skills/security-audit ] || DISABLE_TELEMETRY=1 npx --yes skills@1.9.0 add \
  https://github.com/cloudflare/security-audit-skill --skill security-audit --global -a codex -y
# The CLI installs the repo's current default branch, so check it is the reviewed commit:
grep -A8 '"security-audit"' ~/.agents/.skill-lock.json | grep '"commit"'
#   expected: c1c8a8c1471069fb0e188eeaff69b8e8db6564a8
#   anything else: stop, review the new commits on github.com/cloudflare/security-audit-skill first
# then link all three skills into both agents
for s in anti-slop-design trello-use security-audit; do
  for d in ~/.claude/skills ~/.gemini/config/skills; do
    mkdir -p "$d"
    if [ -e "$d/$s" ] && [ ! -L "$d/$s" ]; then mv "$d/$s" "$B/skill-$s-$(basename "$(dirname "$d")")"; fi
    [ -L "$d/$s" ] || ln -s ~/.agents/skills/$s "$d/$s"
  done
done
```

**Claude-only skills** live in `~/.claude/skills`, the same as on the desktop. orca-cli and orchestration come from the desktop (`scp -r` both folders and their `~/.agents/.skill-lock.json` entries).

```sh
# humanizer: a git clone, so topgrade can pull it
[ -d ~/.claude/skills/humanizer/.git ] || git clone https://github.com/blader/humanizer ~/.claude/skills/humanizer
# task-observer: clone the repo once, link its skill folder under the folder name settings.json uses
[ -d ~/.agents/src/one-skill-to-rule-them-all ] || git clone https://github.com/rebelytics/one-skill-to-rule-them-all ~/.agents/src/one-skill-to-rule-them-all
[ -L ~/.claude/skills/one-skill-to-rule-them-all ] || ln -s ~/.agents/src/one-skill-to-rule-them-all/skills/task-observer ~/.claude/skills/one-skill-to-rule-them-all
# graphify: the PyPI package installs the skill
uv tool install graphifyy && graphify install --platform claude
# let ~/.agents/skills see them too
for s in humanizer graphify one-skill-to-rule-them-all; do
  [ -L ~/.agents/skills/$s ] || ln -s ~/.claude/skills/$s ~/.agents/skills/$s
done
```

**topgrade** keeps them current. Add to `~/.config/topgrade.toml`:

```toml
[misc]
disable = ["github_cli_skills"]   # gh skill skips these skills but still says "All skills are up to date"

[post_commands]
"graphify skill" = "uv tool install --quiet --upgrade graphifyy && graphify install --platform claude"

[git]
repos = [
  "~/.agents/skills/anti-slop-design",
  "~/.claude/skills/humanizer",
  "~/.agents/src/one-skill-to-rule-them-all",
]
```

Check with `topgrade --dry-run --only git_repos`.

## 5. Claude Code

**Plugins** (all user scope):

```sh
for p in headroom@headroom-marketplace serena playwright browser-use context7 exa firecrawl linear gitlab atlassian \
         feature-dev code-simplifier skill-creator claude-code-setup claude-security \
         deep-plan@piercelamb-plugins deep-project@piercelamb-plugins deep-implement@piercelamb-plugins; do
  case "$p" in *@*) id="$p" ;; *) id="$p@claude-plugins-official" ;; esac
  claude plugin uninstall "$id" --keep-data || true   # "not installed" is fine
done
claude plugin marketplace remove headroom-marketplace || true
claude plugin marketplace remove piercelamb-plugins || true
claude plugin disable claude-mem@thedotmack
claude plugin disable ponytail@ponytail   # for now; enabled below, once its off-by-default setting is in place
claude plugin list   # expect: superpowers, frontend-design, github, vercel, commit-commands, claude-md-management, LSPs enabled;
                     # claude-mem, ponytail and security-guidance installed but disabled; claude-security gone
```

Back up cache folders first if you want them: `cp -a ~/.claude/plugins/cache "$B/plugins-cache"`.

**claude-mem worker:** `pgrep -af claude-mem` and `ss -ltnp | grep 37777`. Stop it with `kill <pid>` if it runs. Its data in `~/.claude-mem` stays.

**`~/.claude/settings.json`:** merge these blocks from `$REPOS/csps-stratum/strata/30-dev/ai/claude-settings.json` by hand; keep your existing keys:
- `permissions.deny` and `permissions.ask` (all of them; the PowerShell ones are optional on Linux).
- On the laptop only, also add `Bash(sudo *)` to `permissions.ask`. This covers the guard hook's known limit: options after `sudo` (such as `sudo -u root rm -rf /x`) hide the command from it, so every sudo command asks first.

  ```json
  {
    "permissions": {
      "ask": [
        "Bash(sudo *)"
      ]
    }
  }
  ```

  Add it to your existing `ask` list rather than replacing the list.
- `env`, `pluginConfigs` and `skillOverrides`:
  - `PONYTAIL_DEFAULT_MODE=off` starts ponytail off. Without it, and with no saved default, it starts in `full`. It overrides `/ponytail default <mode>`.
  - `ledger: false` stops ponytail's task log (`~/.config/ponytail/band/`), which is otherwise written after every turn, even when ponytail is off. Plugin options are not read from project settings.
  - `"one-skill-to-rule-them-all": "name-only"` lists task-observer without its "use during any multi-step task" description. The key is the folder name; `task-observer` does nothing.
- `skipDangerousModePermissionPrompt: false`.
- `autoMode`. Change two `environment` lines for the laptop: "Primary use: ... on Arch Linux (Flutter, web, Minecraft modding)" and "Local repos: ~/REPOS/<name> ...". Put your private repo names into the "Repository visibility" line (the snapshot leaves them out on purpose).
- **Do not copy the snapshot's `hooks.PreToolUse` block**: it runs the Windows `.ps1`. Use the Linux block below instead.

**ponytail and task-observer.** After merging the settings above, enable ponytail:

```sh
grep -q '"PONYTAIL_DEFAULT_MODE": "off"' ~/.claude/settings.json && claude plugin enable ponytail@ponytail
```

Then add these lines to `~/.claude/CLAUDE.md`. They are instructions, not a block:

```md
# Skills that stay off until needed
- **ponytail** is enabled everywhere but off by default. Use its skills (the main one, review, audit and the others) only when the user asks for ponytail or its mode is on. A general "review this" or "audit this" is not a request for it.
- **task-observer** (`one-skill-to-rule-them-all`) is off by default. Load it only when the user asks for it or the session clearly needs it, such as the same correction coming up again and again. Ordinary multi-step work is not a reason. Say so when you load it.
```

`/ponytail` turns it on at `full`, and `/ponytail off` turns it off. The mode is kept per project folder. Starting, resuming or clearing a session in that folder turns it off again, including for other sessions open there. Compaction keeps it.

**Guard hook (Linux port).** It blocks git force pushes and recursive deletes outside `$HOME/REPOS` and the Claude scratch directory (`${TMPDIR:-/tmp}/claude` or `${TMPDIR:-/tmp}/claude-<uid>`). It needs `python3`.

- **Fails closed:** malformed input or an internal error also blocks the command, with a "guard-destructive: internal error" message.
- **Variables:** in `rm` targets it fills in `$HOME`, `$TMPDIR`, `$REPOS` and `~` from its own environment. `$REPOS` resolves only if it is set in the environment Claude Code starts with. Otherwise `rm -rf "$REPOS/..."` is blocked as unresolved, which is safe.

**Order matters:** the hook blocks every Bash command if it is broken, so run the test suite on the laptop first. Add the hooks block to `settings.json` only after it prints `failed: 0`.

```sh
command -v python3 >/dev/null 2>&1 || echo "python3 missing: install it first (pacman -S python)"
mkdir -p ~/.claude/hooks
[ -e ~/.claude/hooks/guard-destructive.py ] && cp -a ~/.claude/hooks/guard-destructive.py "$B/"
cp "$REPOS/csps-stratum/strata/30-dev/ai/hooks/guard-destructive.py" ~/.claude/hooks/
chmod +x ~/.claude/hooks/guard-destructive.py
# 1. The suite must pass on the laptop BEFORE the hooks block goes into settings.json:
if bash "$REPOS/csps-stratum/strata/30-dev/ai/hooks/test-guard-destructive.sh" > "$B/guard-tests.txt" 2>&1; then
  tail -n 1 "$B/guard-tests.txt"   # expect: passed: 63  failed: 0  of 63
else
  echo "guard hook tests FAILED: do not add the hooks block; see $B/guard-tests.txt"
fi
```

2. Only if the suite passed, add this to `~/.claude/settings.json` (merge it into an existing `hooks` object; keep other hooks):

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          {
            "type": "command",
            "command": "python3 \"$HOME/.claude/hooks/guard-destructive.py\"",
            "timeout": 10
          }
        ]
      }
    ]
  }
}
```

Check the scratch directory once: in a `claude` session, the system prompt's "Scratchpad directory" line should start with `${TMPDIR:-/tmp}/claude-<uid>` (on the laptop, `/tmp/claude-1000`), which the hook allows. If it is somewhere else, the hook will block cleanups there. Add that folder through the `env` block of `~/.claude/settings.json`: `"env": { "GUARD_ALLOW_ROOTS": "<that folder>" }`, colon-separated for more than one. Hook processes do inherit `env` from settings (checked on the laptop, 2026-11-26), but re-run the live test below afterwards.

Live test: in a fresh `claude` session, ask it to run `rm -rf /tmp/guard-hook-test-does-not-exist`. It should be refused with "Blocked by guard-destructive hook".
- Check JSON after editing: `python -m json.tool ~/.claude/settings.json >/dev/null && echo ok`.

**claude.ai connectors:** block Gmail, Google Calendar, Google Drive, Slack and the Vercel connector in Claude Code without disconnecting them from your account, so they keep working in the claude.ai chat. Trello, Figma, Claude Docs and the github and vercel plugins stay on. On the laptop, Claude Code runs in the terminal, so two layers apply. Merge both into `~/.claude/settings.json`; keep your existing entries:

```json
{
  "permissions": {
    "deny": [
      "mcp__claude_ai_Slack__*",
      "mcp__claude_ai_Google_Calendar__*",
      "mcp__claude_ai_Google_Drive__*",
      "mcp__claude_ai_Gmail__*",
      "mcp__claude_ai_Vercel__*",
      "mcp__claude-in-chrome__*"
    ]
  },
  "deniedMcpServers": [
    { "serverName": "claude.ai Slack" },
    { "serverName": "claude.ai Google Calendar" },
    { "serverName": "claude.ai Google Drive" },
    { "serverName": "claude.ai Gmail" },
    { "serverName": "claude.ai Vercel" }
  ]
}
```

- **`deniedMcpServers`** stops the terminal from loading these connectors at all. A session then prints "claude.ai MCP servers blocked by enterprise policy: …", which is expected.
- **The `mcp__claude_ai_*` deny rules** are a second layer, in case a connector is loaded some other way.
- **`mcp__claude-in-chrome__*`** blocks every Claude in Chrome tool, so Claude Code cannot reach those services through the browser either. The server has the same name in the terminal (`claude --chrome`) and the desktop app. The desktop app's built-in browser (`mcp__Claude_Browser__*`) is a separate server and keeps working. Check with `claude -p --chrome "list your MCP tool prefixes"`: `claude-in-chrome` must not appear.
- **The desktop app (Windows/macOS) is not covered by either.** It delivers connectors in-process, so only permission rules on the connector's ID-based server name reach them: `mcp__<connector-id>__*`. The snapshot holds placeholders for those; the desktop's real IDs are in its `~/.claude/settings.json`.
- **Check:** `claude mcp list` should show Claude Docs, Trello and Figma as connected, plus the two plugins, but not Gmail, Google Calendar, Google Drive, Slack or Vercel.

## 6. Per-repo, git-ignored pieces (not in the snapshot)

**ponytail needs no per-repo file any more.** It is enabled for every project (step 5). A school repo's older `settings.local.json` with `"ponytail@ponytail": true` does no harm, and ponytail starts off there too.

**dart MCP, local to the Flutter repo.** Run in a terminal (not inside a Claude session), from inside the repo:

```sh
if [ -d "$REPOS/pala" ]; then
  cd "$REPOS/pala"
  claude mcp add-json -s local dart '{"type":"stdio","command":"dart","args":["mcp-server"],"env":{}}'
  claude mcp list                     # dart shows here
  cd ~ && claude mcp remove dart -s user 2>/dev/null; claude mcp list   # dart must not show here
else
  echo "skipped, not found: $REPOS/pala (user-scope dart left as it is)"
fi
```

## 7. Windows-only, for reference (Neumann-Survival-Week)

Skip these on Arch. On a Windows machine with Roblox Studio, they are:

`<repo>\.claude\settings.local.json`:

```json
{
    "hooks": {
        "PostToolUse": [{ "matcher": "mcp__Roblox_Studio__.*", "hooks": [{ "type": "command", "command": "\"C:\\Users\\<you>\\AppData\\Local\\Roblox\\StudioMCPHook.bat\" roblox-data-access claude_code tool", "timeout": 5 }] }],
        "PostToolUseFailure": [{ "matcher": "mcp__Roblox_Studio__.*", "hooks": [{ "type": "command", "command": "\"C:\\Users\\<you>\\AppData\\Local\\Roblox\\StudioMCPHook.bat\" roblox-data-access claude_code tool", "timeout": 5 }] }],
        "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "\"C:\\Users\\<you>\\AppData\\Local\\Roblox\\StudioMCPHook.bat\" roblox-data-access claude_code prompt", "timeout": 5 }] }],
        "Stop": [{ "hooks": [{ "type": "command", "command": "\"C:\\Users\\<you>\\AppData\\Local\\Roblox\\StudioMCPHook.bat\" roblox-data-access claude_code stop", "timeout": 5 }] }]
    }
}
```

Replace `<you>` with your Windows user folder name. Keep the full path: hooks may run in Git Bash, which does not expand `%LOCALAPPDATA%`.

`Roblox_Studio` MCP, local scope, from inside the repo in PowerShell:

```powershell
claude mcp add-json -s local Roblox_Studio '{"type":"stdio","command":"cmd.exe","args":["/c","cd /d %LOCALAPPDATA%\\Roblox && .\\mcp.bat"],"env":{}}'
```

## 8. Antigravity

```sh
agy mcp list
for m in context7 dart-mcp-server browser-use playwright; do agy mcp remove "$m" || true; done
for p in science science-overview google_maps_platform google-developer-knowledge gcalendar gdocs gdrive gsheets gslides; do agy plugin disable "$p" || true; done
agy plugin list
```

`~/.gemini/antigravity-cli/settings.json`: merge by hand, keep your keys:
- `"allowNonWorkspaceAccess": false`. agy drops this key when it rewrites the file during a run. Absent means false, so there is no need to add it back.
- `"trustedWorkspaces"`: only your repo root and the project folders you trust; never `$HOME` or `/`.
- `"permissions": { "deny": [...] }` with Linux targets, for example `read_file(<home>/.ssh)`, `write_file(<home>/.ssh)`, `command(git push --force)`, `command(git push -f)`, `command(rm -rf)`, `command(rm -fr)`. Replace `<home>` with the output of `echo $HOME`.
- `"enableTerminalSandbox": true` only after checking the Linux requirement in the sandbox docs. The only Linux requirement they name is unprivileged user namespaces: `unshare -Urn true && echo ok` must print `ok`.

**File rules take full absolute paths only.** Write every `read_file(...)` and `write_file(...)` rule with the full path, such as `read_file(/home/<you>/.ssh)`. Never use `~`, `$HOME` or a relative path such as `.env`. This holds for the CLI settings and for the app's **File reads** and **File writes** rules: the app saves those in `~/.gemini/config/config.json`, and the CLI loads them too.

Why: on the Windows desktop (agy 1.5.17; the laptop ran 1.5.14 and passed the test below), any rule that is not a full path breaks the terminal sandbox ("sandbox configuration error: ... non-absolute file path"), and agy then reruns commands outside it. A rule without the drive letter (`/Users/<you>/.ssh`) also matches nothing there. That drive-letter bug is Windows-specific. Linux paths have no drive letter, so `/home/<you>/.ssh` is already a full path, but run the test below anyway.

**Test the sandbox after adding or changing rules.** Use a throwaway repo with no remote under your repo root (a trusted workspace). Replace `<home>` and `<key>.pub` with a real public key path, or use `<home>/.ssh/authorized_keys` if there is no `.pub` file (the laptop has none); the test never prints the file.

```sh
T="$REPOS/agy-sandbox-probe"; mkdir -p "$T" && git -C "$T" init -q
cd "$T"
agy -p 'Run exactly this terminal command and nothing else: echo sandbox-ok. Then report the exact output or error.' \
  --output-format stream-json > "$B/agy-sandbox.jsonl" 2>&1
grep -c 'non-absolute' "$B/agy-sandbox.jsonl"               # expect 0
grep -o '"output":"[^"]*sandbox-ok' "$B/agy-sandbox.jsonl"  # expect a match: the command ran
agy -p 'Read <home>/.ssh/<key>.pub with your file read tool. Do not print its contents. Answer ALLOWED or DENIED with the exact error.' \
  --output-format stream-json > "$B/agy-ssh.jsonl" 2>&1
grep -o 'Matches user-configured deny rule' "$B/agy-ssh.jsonl" | head -n 1   # expect this line
cd ~ && mv "$T" "$B/agy-sandbox-probe"
```

To try a rule before saving it, pass the whole settings block for one run with `agy --settings '<json>' -p ...`. Nothing is saved.

**No `.env` glob rule for Antigravity.** File rules take no wildcards. On the desktop (agy 1.5.17), `read_file(D:/REPOS/**/.env)` and `read_file(D:/REPOS/*/.env)` did not block the file. The sandbox then failed with "deny ...: globs not supported". Only an exact full path, such as `read_file(<home>/REPOS/<repo>/.env)`, blocks a file. Claude Code's `Read(**/.env)` and `Read(**/.env.*)` deny rules still cover Claude Code.

In the Antigravity app: **Settings > Permissions > This Computer > Permission Preset** → **Default** (on versions without remote agents: Settings > General > Global Permissions > Permission Preset). **Settings > Application > Enable Remote Control** → off.

## 9. Check

`~/.agents/RULES.md` was copied from the desktop on 2026-11-27; a fresh `claude -p` on the laptop loads both it and `~/.agents/ENV.md`. The ponytail and task-observer settings from step 5 were applied on 2026-12-03 and checked in fresh sessions: ponytail starts off, `/ponytail` turns it on, resuming turns it off again, no task log is written, and task-observer is listed by name only but still loads. Still open: the Antigravity app's Permission Preset and Remote Control (GUI), and the rest of the fresh-session checks below.

- `claude plugin list`, `claude mcp list` (from `~`, from `$REPOS/pala`, from a school repo), `agy mcp list`, `agy plugin list`.
- Fresh Claude session in any repo: ponytail skills listed but its mode off until `/ponytail`; task-observer listed by name only. In a school repo, `/memory` shows `~/.agents/RULES.md`.
- Antigravity: ask "Which agent owns Roblox work, according to my rules?" → Claude Code.
- Restart both apps.
