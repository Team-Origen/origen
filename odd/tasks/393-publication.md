# Publish #393 for review
Deliver `feat/393-core-interface` to `Team-Origen/origen:develop` as one non-closing PR.
Original contract #392; #394 and parent #289 remain separate.

## Specs

- S1: “publicar la rama, crear el PR”
- S2: “documentar lo que se hizo”

## Tasks

- T1 · S1/S2 · Bundle verified local evidence and reconcile `origin/develop` conflicts without undoing approved lifecycle behavior · in progress · commit pending · Risk: item 2/3.
- T2 · S1/S2 · Verify the reconciled candidate, publish one PR to `develop`, and link evidence without closing #393 · pending.

## Log

L1: Prosigue entonces con publicar la rama, crear el PR, documentar lo que se hizo

L2: Verified no PR exists for the branch; target base explicitly `develop`. Web default is `main`. Fresh `origin/develop` is `ac09671` (PRs #581 and #588). Merge preview found conflicts in lifecycle source, lifecycle docs and three tests. Reuse upstream lifecycle rules rather than keeping parallel enforcement; preserve frontend availability, scoped session behavior and observable tests. Carry two local verification notes; do not stage `.worktrees/`.
