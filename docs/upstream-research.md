# Upstream research: swipekey (Snouzy/swipekey)

Researched 2026-11-27 from the local clone and fetched GitHub pages (no API; REST was rate-limited). Every claim cites its source.

## (a) What it is

A macOS menu-bar app (Swift 5.9+, macOS 13+) that turns trackpad gestures into keystrokes/clicks/shell commands and remaps keys, per app or website, configured via one JSON file (`README.md:5-7`, `Package.swift:6`). Pipeline: raw touches from Apple's private `MultitouchSupport` → recognizers → engine → actions (`README.md:25-30`). Ships with a SwiftUI settings window (Bindings/Keys/Sensitivity/Exclusions tabs), a LaunchAgent for login start, and a menu-bar icon (`README.md:71-92`, `Makefile:50-61`).

## (b) Goals and non-goals

- Core goal: map gestures to keys reliably and stay a small, extensible addition point ("the next gesture or action is a small addition, not a rewrite", `README.md:21`); recognition tuned on 169 real swipes, 168 recognized (`README.md:32`).
- Recognition design: goals = reliable varied swipes, learning from user examples, explainable decisions; non-goals = no opaque models, no new gesture types, no binding changes; anti-goals = no false fires during scrolling (2-finger learning can never get more eager), no silent drift, no >~100ms delay (`docs/superpowers/specs/2026-10-19-smarter-recognition-design.md:53-72`).
- Keys-tab design: goals = see/create/edit/delete remaps in-window, applied live; non-goals = no per-app double taps, no new remap kinds; anti-goals = never swallow keys or leave keyboard stuck (`docs/superpowers/specs/2026-10-20-keys-tab-design.md:13-32`).
- Process: spec → checkbox implementation plan → build → measured on real traces → review with Mathias (`docs/superpowers/plans/2026-10-19-smarter-recognition-step1.md:1-14`).

## (c) How it is built: mixed, human-directed + AI-assisted

Evidence points to one human (Mathias/Snouzy) directing agentic coding workers:

- All 30 commits authored by "Mathias <mathiasnouzy@gmail.com>" over 2026-10-15→2026-11-04 (`git log --format='%h %ad %an %s' --date=short`); long descriptive messages, often multi-paragraph (`git log --stat`, e.g. `26e2519`).
- Plans open with "For agentic workers: REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development…" (`docs/superpowers/plans/2026-10-19-smarter-recognition-step1.md:3`, same in `2026-10-20-keys-tab.md:3`); specs say "Left to the builder", "the builder must verify", "The exact rule is the builder's call" (recognition spec `:82,:114,:169-173`).
- Specs record human decisions ("My call", "Mathias agreed", "Mathias: 'la segmentation…arrivera plus tard'", teach spec built "overnight…with Mathias's go-ahead", `2026-10-20-keys-tab-design.md:21`, `2026-10-20-teach-design.md:3`); commit `26e2519` "Teach: fixes from review" shows a review loop.
- Review traces: "Review Focus" sections with named failing-test expectations per plan; CI (`swift build -c release` + `swift test` on macos-15, `.github/workflows/ci.yml:9-14`) gates merges; no PRs exist (all pushes direct to `main`), so review is human↔agent, not GitHub PR review (`https://github.com/Snouzy/swipekey` page data: PR count 0, fetched 2026-11-27).

## (d) Maintainer quality: high, with one open flag

- Code discipline: recognition/UI cleanly separated (`SwipeKeyCore` testable without trackpad, `Package.swift:12-14`); doc comments on threading and edge cases (spot-check `Sources/SwipeKeyCore/Engine.swift:28-60`); ~9.3k lines total across Sources+Tests (`wc -l`).
- Test discipline: 13 test files incl. replayed real-touch fixtures (`Tests/SwipeKeyCoreTests/`, `Fixtures/`); plans require RED/GREEN per task and fixture baselines.
- Docs discipline: 337-line README with recipes, config reference, caveats; specs/plans versioned in `docs/superpowers/`.
- Transparency: caveats openly state private-API risk and Accessibility re-grant friction (`README.md:327-334`); license MIT (`LICENSE:1-3`).
- Responsiveness: not assessable — 0 issues, 0 PRs on GitHub (fetched repo page, 2026-11-27), so no public interaction history.
- Flag: latest CI run on `main` (#27, commit `0d4879c`, 2026-11-04) shows FAILURE while earlier runs mostly SUCCEED (`https://github.com/Snouzy/swipekey/actions`, fetched 2026-11-27); cause unchecked (logs not fetched), so treat as unverified, possibly flaky macOS runner.

## (e) Other findings

- Age/maturity: repo created 2026-10-15, HEAD `0d4879c` == remote `main` (fetched repo page `createdAt`, `currentOid`); 30 commits in 3 weeks, version `0.1.0`, no releases/tags — young but working, installable via `make install` (`support/Info.plist`, `Makefile:50-61`). Last commit 2026-11-04 (~3 weeks before this report).
- Bus factor: 1 — single author, no contributors visible (git log; repo page shows contributors section but no other author observed).
- Technical risks: depends on private `MultitouchSupport` (stable ~a decade per README, but breakable by OS update); needs Accessibility permission + AppleScript browser-URL access (per-browser prompt, Firefox unsupported) (`README.md:131,329`).
- Forkability: good — MIT license; identifiers are generic (`io.github.swipekey`, `Swipekey.app`, `~/.config/swipekey/`) with no personal hardcoding except author name in copyright (`Makefile:1-8`, `support/Info.plist`, `LICENSE:3`).
- Traction: minimal — 2 stars, 0 forks, 0 watchers, 0 releases (fetched repo page, 2026-11-27). Maintainer profile "Snouzy (Mat B.)" also shows `workout-cool` (fitness platform) and `m6b9-telegram-notifier` (Node.js) pinned (`https://github.com/Snouzy`, fetched 2026-11-27).
