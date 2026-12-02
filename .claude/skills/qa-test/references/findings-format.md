# Findings format (shared by all three reviewers)

Every reviewer returns its report in exactly this shape so the orchestrator can verify, dedupe and merge without reinterpreting. Return it as your final message (not a file).

## Severity

Pick the level by consequence, not by how confident or how much effort the fix is.

| Level | Meaning |
|---|---|
| **Blocker** | A crash or data loss, a broken critical flow (start workout, log set, end session), or an exploitable security flaw that exposes the owner's keys or data. Fix first. |
| **High** | The user would notice it: an HIG or accessibility violation, a measurable battery/performance cost, a real security weakness, or a breach of CLAUDE.md rules. |
| **Medium** | Clear quality gap: inconsistency, duplication, a missing edge state. |
| **Low** | Polish and nits. |

## Confidence

- **Confirmed**: you saw it in the code, a screenshot, the audit output, a build log or a test result. Quote the evidence.
- **Likely**: strong inference from code, but needs a run you couldn't do (for example on-device energy use).
- **Needs check**: plausible but unverified; say exactly what would confirm it.

Prefer fewer, confirmed findings over many speculative ones. A false Blocker costs the user more than a missed Low.

## Out of scope

SweatBook is a personal app, run in developer mode and never published. Don't report anything that exists only for App Store publication or legal compliance: App Review rules, privacy manifests, nutrition labels, export compliance, consent or disclosure screens, terms, disclaimers, age ratings, licences, App Store Connect metadata, review notes or demo paths. Apple's quality bar for usability, UX, accessibility, performance and security is fully in scope.

## Report template

```markdown
# <Reviewer name>: <one-line verdict>

## Findings

### <PREFIX>-1 · <Severity> · <Confidence> · <short title>
- **Where:** `path/to/File.swift:123` (or screenshot name, or build setting)
- **Evidence:** <quoted code, observed behaviour or log line>
- **Rule:** <HIG page / Apple developer doc / OWASP MASVS id / CLAUDE.md section — only cite what you actually read this run>
- **Impact:** <what happens to the user, their data or the battery>
- **Fix:** <concrete change: which API or token, which file>

### <PREFIX>-2 …

## Checked and passing
- <area you examined and found fine, one line each, so the coverage is visible>

## Couldn't check
- <what needs a device, Instruments, or a human, and how to check it>
```

Prefixes: `UX` (UX/UI reviewer), `CODE` (senior developer review), `SEC` (security auditor). Order findings by severity, most severe first.
