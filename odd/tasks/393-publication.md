# Publish #393 for review
Deliver `feat/393-core-interface` to `Team-Origen/origen:develop` as one non-closing PR.
Original contract #392; #394 and parent #289 remain separate.

## Specs

- S1: “publicar la rama, crear el PR”
- S2: “documentar lo que se hizo”

## Tasks

- T1 · S1/S2 · Bundle verified local evidence and reconcile `origin/develop` conflicts without undoing approved lifecycle behavior · verified on `46f91c3` · Risk: items 2/3/4.
- T2 · S1/S2 · Publish one non-closing PR to `develop` with this evidence · publication reference recorded in GitHub.

## Log

L1: Prosigue entonces con publicar la rama, crear el PR, documentar lo que se hizo

L2: Verified no PR exists for the branch; target base explicitly `develop`. Web default is `main`. Fresh `origin/develop` is `ac09671` (PRs #581 and #588). Merge preview found conflicts in lifecycle source, lifecycle docs and three tests. Reuse upstream lifecycle rules rather than keeping parallel enforcement; preserve frontend availability, scoped session behavior and observable tests. Carry two local verification notes; do not stage `.worktrees/`.

L3: Resolved the merge at `46f91c3`. `lib/origen/booking/lifecycle.ex`, lifecycle documentation, and `mix.lock` match `origin/develop`. Agenda views translate upstream `:attendance_not_allowed` into the explanatory Spanish message. Fixture changes keep the public cancellation/attendance assertions and obey the new time rules; no test was skipped to reconcile the merge.

L4: Local verification: 120 focused tests, five corrected-fixture tests, and 1,416 full-suite tests passed (35 skipped, eight `postgres_security` excluded); the independent focused run passed 79. Format, warnings-as-errors compilation, assets, and three CI policy unit tests passed locally. Dedicated PostgreSQL security checks, Sobelow, and Dialyzer belong to the PR CI in this delivery. The pre-existing dependency advisories from `mix deps.get` did not change `mix.lock` relative to `develop`.

L5: One PR as requested; review sections follow the coherent implementation boundaries `2f96ef3` (presentation), `979a621` (internal access), and `5f5978e` (attendance UI) reconciled at `46f91c3`. Use `Refs #393`, not an automatic issue close. No merge, formal closure, or explicit interface approval was authorized by this request.
