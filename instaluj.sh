#!/bin/bash
# Napojí repo rozhovory/ do složky ButterCutu. Spouštěj ze složky ButterCutu:
#   rozhovory/instaluj.sh
# Dá se pouštět opakovaně (po git pull s novými soubory). Nic nepřepisuje:
# existující soubory nechá být a jen upozorní.
set -euo pipefail

BC="$(cd "$(dirname "$0")/.." && pwd)"
O="$BC/rozhovory"
[ -f "$BC/lib/buttercut/library.rb" ] || { echo "rozhovory/ musí ležet přímo ve složce ButterCutu ($BC není ButterCut)." >&2; exit 1; }
cd "$BC"

link() { # link <cíl odkazu> <kde odkaz vytvořit>
  if [ -L "$2" ]; then ln -sfn "$1" "$2"
  elif [ -e "$2" ]; then echo "  ! $2 už existuje a není odkaz, nechávám ho být"
  else ln -s "$1" "$2"; echo "  + $2"
  fi
}

echo "Skilly:"
for d in "$O"/skills/*/; do n=$(basename "$d"); link "../rozhovory/skills/$n" "skills/$n"; done

echo "Agenti:"
mkdir -p .claude/agents
for f in "$O"/agents/*.md; do n=$(basename "$f"); link "../../rozhovory/agents/$n" ".claude/agents/$n"; done

echo "Úsporné skilly (~/.claude/skills):"
mkdir -p "$HOME/.claude/skills"
for d in "$O"/claude-skills/*/; do n=$(basename "$d"); link "$O/claude-skills/$n" "$HOME/.claude/skills/$n"; done

echo "Návod a pravidla:"
link rozhovory/NAVOD.md NAVOD.md
if [ ! -e CLAUDE.local.md ]; then
  cp "$O/sablony/CLAUDE.local.md" CLAUDE.local.md
  echo "  + CLAUDE.local.md (vyplň sekci Tento počítač)"
elif ! grep -q '@rozhovory/PRAVIDLA.md' CLAUDE.local.md; then
  printf '@rozhovory/PRAVIDLA.md\n\n%s\n' "$(cat CLAUDE.local.md)" > CLAUDE.local.md
  echo "  + CLAUDE.local.md načítá rozhovory/PRAVIDLA.md"
fi
if [ ! -e libraries/settings.yaml ]; then
  mkdir -p libraries && cp "$O/sablony/settings.yaml" libraries/settings.yaml
  echo "  + libraries/settings.yaml"
fi

# ButterCut git o našich souborech nemá vědět (jinak by vadily při aktualizaci).
if [ -d .git ]; then
  for p in /rozhovory/ /CLAUDE.local.md /NAVOD.md '/.claude/agents/user-*'; do
    grep -qxF "$p" .git/info/exclude || echo "$p" >> .git/info/exclude
  done
fi

echo
echo "Hotovo. Další kroky:"
[ -f .buttercut_env ] || echo "  - V Claude Code v této složce řekni: „set up my mac“ (nainstaluje FFmpeg, WhisperX…)."
grep -q '\[NÁZEV\]' CLAUDE.local.md && echo "  - Řekni Claudovi: „vyplň Tento počítač v CLAUDE.local.md“."
command -v gh >/dev/null || echo "  - Kvůli zprávám mezi Macy nainstaluj GitHub CLI (gh) a přihlas se: gh auth login."
echo "  - Začni novou konverzaci, ať se načtou skilly a agenti."
