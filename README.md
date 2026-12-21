# Pocket Usage

Pocket Usage is a KDE Plasma 6 panel widget for Codex and Claude Code. Click either percentage to see remaining allowances, local reset times and billing details. The panel shows the first active window for each provider and hides providers without a current reading.

![Pocket Usage showing example Codex and Claude Code allowances, reset times, and billing dates](docs/pocket-usage.png)

## Installation

Use a KDE host terminal with Python 3.11+, Git, `kpackagetool6`, and the Plasma 5 Support executable data engine. The reader expects signed-in CLIs at `~/.local/bin/codex` and `~/.local/bin/claude`.

From the repository root, install the widget without copying Git history:

    git archive --format=zip -o /tmp/pocket-usage.plasmoid HEAD metadata.json contents
    kpackagetool6 -t Plasma/Applet -i /tmp/pocket-usage.plasmoid

Right-click the panel, choose **Add Widgets**, and add **Pocket Usage**. To upgrade, repeat the archive command and replace `-i` with `-u`. Log out and back in if Plasma retains an older version.

For optional Claude Code status line updates, run the following after Claude Code has created `~/.claude/settings.json`. This replaces the status line command with a wrapper and forwards input to your previous command.

    python3 ~/.local/share/plasma/plasmoids/local.pocket.autousage/contents/scripts/usage.py hook

## Reading the popup

The Codex period end comes from the local signed-in account metadata. Claude Max renewal is an estimate based on the subscription start date and a monthly cycle. Check Billing for cancellation, changes of plan, or the exact charge date.

Usage limits are percentages. The app does not estimate tokens remaining from those percentages.

## Data sources

The widget reads local data once a minute and on opening. It checks Codex through the signed-in CLI app server every five minutes and Claude's plan through claude auth status every fifteen minutes. Refresh forces both checks. Claude allowances use the latest matching Claude Code utilization cache or status line reading. Older readings show a timestamp. Refresh cannot request a new Claude allowance on its own.

The wrapper forwards the original status line input to the existing HUD. It saves only the account identifier, percentages, window lengths, reset times and timestamps from that input. The plan and Codex snapshot are also cached. Files in ~/.cache/pocket-usage are private to your user. Keep ~/.config/pocket-usage/original.json, the saved HUD command, until you undo the integration. The cache is local to this user and isn't separated by account.

## Removal

Run this before removing the widget to restore the previous Claude HUD command:

    python3 ~/.local/share/plasma/plasmoids/local.pocket.autousage/contents/scripts/usage.py unhook

Then enter Plasma edit mode, remove Pocket Usage from the panel and run this in a KDE host terminal:

    kpackagetool6 -t Plasma/Applet -r local.pocket.autousage

The local SVG marks are from Simple Icons (OpenAI v11.15.0 and Claude v14.11.0), recolored for the dark panel.
