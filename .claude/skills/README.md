# CALarm agent skills

Project-scoped agent skills for the CALarm iOS repo. Invoke by name or let the agent match
from description triggers.

These live under `.claude/skills/`, which Claude Code, Cursor and GitHub Copilot all read
natively. `.agents/skills` is a symlink here for Codex. Add new ones in this directory —
never through a symlink, because Claude Code refuses to write into one. See
[AGENTS.md](../../AGENTS.md).

| Skill | Use when |
|-------|----------|
| [calarm-alarmkit-reschedule](calarm-alarmkit-reschedule/SKILL.md) | Editing AlarmScheduler, ScheduleStore, snooze/cancel logic |
| [calarm-stacked-live-activities](calarm-stacked-live-activities/SKILL.md) | Multiple Dynamic Island cards, out-of-order timers |
| [calarm-device-deploy-verify](calarm-device-deploy-verify/SKILL.md) | USB/Wi-Fi deploy, stale build on device |
| [calarm-build-version-stamp](calarm-build-version-stamp/SKILL.md) | CFBundleVersion date format, Settings build display |
| [calarm-testflight-fastlane](calarm-testflight-fastlane/SKILL.md) | TestFlight upload, ASC API, fastlane lanes |
| [calarm-testflight-ship-git](calarm-testflight-ship-git/SKILL.md) | Commit, push, and ship a beta end to end |
| [calarm-live-activity-deep-links](calarm-live-activity-deep-links/SKILL.md) | Island tap behavior, `calarm://` deep links |
| [calarm-occurrence-identity](calarm-occurrence-identity/SKILL.md) | Recurring events, per-occurrence IDs, preference migration |
| [calarm-trust-diagnostics](calarm-trust-diagnostics/SKILL.md) | Permission banners, test alarm, schedule failures |
| [calarm-release-pipeline](calarm-release-pipeline/SKILL.md) | ship.sh + lib/pipeline.sh, doctor, porting the pipeline |
| [calarm-app-icon-alpha](calarm-app-icon-alpha/SKILL.md) | App icon transparency rejection, logo processing |
| [calarm-ios-ui-design](calarm-ios-ui-design/SKILL.md) | View polish, HIG alignment, design tokens, UI consistency |
| [calarm-site-sync](calarm-site-sync/SKILL.md) | Website or App Store text out of date, release review of `docs/` |
| [herdr-remote-build](herdr-remote-build/SKILL.md) | Run and monitor any long remote job in a persistent `hc` (herdr-core) terminal |

## Agents (delegation)

- `.claude/agents/calarm-ship-ready.md` — final-mile code audit + device deploy
- `.claude/agents/calarm-app-store-prep.md` — metadata, fastlane, ASC checklist

Skills are narrow references; agents orchestrate broader release workflows.
