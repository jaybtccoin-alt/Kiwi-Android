# Kiwi / 猕猴桃 — Codex engineering handoff

## Goal and authority
Build a lean, efficient, smooth and stable independent Android client based on the GPL-3.0 upstream. Keep existing legitimate features, account data separation and normal update safety checks. Learn from the MIT reference project without wholesale merging. Work autonomously through a bounded batch: inspect, plan, edit, review, test, fix and report; do not ask for routine approval. Stop for new permissions, signing secrets, paid calls outside the authorized budget, material product decisions, or actual device testing. Never weaken authorization, authentication, integrity verification, content protection or access restrictions. No credentials, user data or private files to external models.

## Starting point
- Repo: jaybtccoin-alt/Kiwi-Android. Base branch for this task: kiwi/v1, code commit f897166e98ff5e20bec0c4e397583d446004467f. Preserve main.
- Main original baseline: cf50f62264815c6dd374f9c152118e909b81fc84 (upstream cf3fe7c79f71e083f9d66c5d5826d72c7553fa9c with CI changes). Red upstream OOIUa/hongguo-android v0.8.7 GPL-3.0.
- Reference: kadaliao/kaixinguo-android v0.11.0, 3e32cb07becf161a947e4702868a8767eacfd7e8, MIT. Preserve required license and copyright notices when reusing code.
- V1 has already reused the recommendation ID regex, removed large intermediate lists from the cover preloading window, added regression tests, and enabled Gradle dependency caching.
- Verified CI runs: original 47345457170 (230 s), first V1 47345652126 (245 s), second V1 47347764050 (238 s); all passed testDebugUnitTest and assembleDebug; APK 27309254 bytes in all three logs. CI times are not app runtime performance measurements. No real-device performance validation yet. Current CI uploads test results, not an APK.
- Private AI-Dev-Hub separate repository contains validated Qwen, Tencent and AIHubMix credentials in Actions Secrets and provider-check/parallel-audit workflows. The successful static audit run 47341281195 covered home, playback scheduling and ordinary cache/thread contention (17834 tokens; two reports truncated). External AI invocation is optional and NOT authorized by this handoff: use no additional paid provider calls until an explicit budget is agreed. No keys in this public repo, APK, logs or Codex prompt. Do not assume access to the private repository.

## Engineering decisions from prior review
- Prioritize actual bottlenecks, small changes, existing components, minimal allocations and clear ownership; avoid unnecessary frameworks.
- HongguoViewModel.requestHome clears the home list during refresh; inspect same-feed refresh behavior, account/owner change, error/retry, cancellation/version guards and loading states. A bounded, ordinary metadata snapshot is a candidate, not a requirement to add code blindly. Never show one account's cached data to another or bypass normal authorization. Avoid caching sensitive data or automatically playing stale content. If cache design cannot preserve semantics, defer it and explain.
- RecommendationHistory already has bounded per-owner ID history. Preserve semantics, cancellation and durable recovery. Do not skip writes merely because IDs match if that would change eviction/recency semantics.
- Cover window now selects at most 9 candidates without copying the entire tail. Do not regress.
- Playback: only inspect ordinary Media3 lifecycle, task cancellation, UI scheduling and resource ownership. Do not alter content access, media protection, authentication or stream entitlement. Validate coroutine Channel.trySend semantics before accepting a duplicate-release claim. Do not remove explicit release without confirming ownership. Preserve integrity checks.
- Cache: verify Android SharedPreferences.apply same-process visibility before asserting stale reads; preserve corrupt-data recovery and integrity validation. Avoid risky global lock refactors until correctness tests exist.
- Build efficiency: distinguish dependency downloads from compilation; use same cache/runner conditions, do not treat single CI timing as runtime evidence.

## First bounded Codex task
1. Read current code, tests and workflow. Establish build environment JDK 17, Android SDK 36, Gradle wrapper. Inspect any existing changes and avoid overwriting user work.
2. Select one coherent batch of low-risk home UI/state or general allocation improvements, using source evidence. Prefer a useful measurable optimization over arbitrary line-count reduction. Add tests for relevant cancellation, refresh/error behavior and account isolation when touched. Do not rewrite whole modules.
3. Run bash gradlew --no-daemon testDebugUnitTest assembleDebug (or report environment blocker accurately). Fix only task-related failures, bounded to two repair cycles; don't loop endlessly. Compile instrumented tests when feasible; do not claim they ran if they didn't. Never claim actual device speed without measurement.
4. Produce a reviewable diff or PR targeting kiwi/v1, no automatic merge to main, no production release, no new dependencies without justification. Provide changed files, tests, APK size if built, known limits, next steps and a concise comparison with baseline.
5. Stop at a working, reviewable candidate or a clearly documented blocker. This is a bounded task, not an unlimited autonomous run.

## Later milestones, not required in this batch
Independent package ID and branding (Kiwi / 猕猴桃), preserve upstream updater with our own release manifest, fixed signing identity and monotonically increasing versionCode; require approval before signing/release. Dual-upstream incremental review of public changes with selective merge, regression/performance gate, compatible licensing. Benchmark cold start, first frame, episode transition P50/P95, peak memory, APK size on equal device/network/cache conditions. No runtime performance claim until measurements exist. Do not add arbitrary remote executable code for updates.

Report to the owner in Chinese, direct and concise. No repeated confirmation for ordinary engineering work.
