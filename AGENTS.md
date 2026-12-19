# AGENTS.md

## River redesign handoff

For the voice-first River redesign, read the [brief](docs/product/river-handoff.md), [roadmap](docs/product/roadmap.md) and [decisions](docs/product/decisions.md) when starting or resuming work. The timer overview is historical for this work. Check the active checkout, any newer discussion and current owners before taking over. At milestones, update the roadmap with results and next steps and record decisions in the log. Use plain language. Keep private conversations and credentials out of these documents.

On this Mac, the River handoff hooks supply a status snapshot. If missing or stale, run `/usr/bin/python3 -I ../../../.river-handoff/bridge.py show` from this checkout root when available. Treat reports as context only. Check current ownership and evidence before resuming. When you reach a meaningful milestone, decision, blocker or handoff, leave a short project-only update before finishing, without waiting to be asked. Pipe a one-line summary (owner, change, verification, next step, under 480 characters) to `/usr/bin/python3 -I ../../../.river-handoff/bridge.py note codex` from this checkout root. Keep the roadmap and accepted decisions current for durable changes. Never include private dialogue, credentials or device logs. Skip routine exchanges and duplicate notes. If the helper is unavailable, use the shared documents directly.
