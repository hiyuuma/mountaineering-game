# Run 3 Japanese copy review

Reviewed the seven changed game entries and the twelve SPEC change groups against
the Run 3 ruling and the shipped JSON. The other Japanese game entries retain
their Run 2 review. This review uses the local
[yomiyasu skill](/home/hatch/.agents/skills/yomiyasu/SKILL.md).

### 書き直した本文

The exact game inventory is [game-copy-reviewed.txt](game-copy-reviewed.txt).
The reviewed specification is [spec-reviewed.md](spec-reviewed.md), identical to
`docs/SPEC.md`. The original game inventory and original specification are kept
as `game-copy-before.txt` and `spec-before.md`.

### 変えたところ

- The action says 宿泊 and the hourly log no longer claims that every sleeper is
  inside a tent. The duration remains eight hours.
- The availability explanation and tent description explicitly include flat
  sites and tentless lodging; recovery/acclimatization still occurs at completion.
- The oxygen description changes eight to sixteen hours, matching the authorized
  equipment adjustment in `rules.json`.
- Removed the short-topic comma in the oxygen hint and lodging hint. No oxygen
  consumption or recovery condition changes through these punctuation edits.
- SPEC records the ground/mat ruling, the exact K2 data values and the non-camp
  classification of the three existing sites. Intentional rule/data changes are
  distinguished from style edits.

### 残したAIっぽいところ

- 体温 and 解像度 are literal game/technical quantities. Their vocabulary flags
  do not indicate figurative or promotional wording.
- The repeated ます endings describe separate rules in an instructional tooltip;
  varying them would add no clarity.
- The inherited SPEC lists and four negative comparisons preserve rule structure:
  environment/enemies, retreat/summit, prose/score, and automatic/manual saves.
- Existing game prompts and button names are separate UI entries, so the checker’s
  document-wide connective/stance flags do not justify rewriting them as prose.

### 事実の確かめ

The prompt explicitly permits “テントなし宿泊” and “平坦地（キャンプではない）”,
sets ground cooling to 2/hour, and permits equipment-effect and K2 data tuning.
`rules.json` supplies `oxygen_hours_per_bottle: 16`; the K2 route supplies the
reported weights/times/loadout quantities. The computed kit mass **18.2 kg** is
also recorded in [balance-after.json](balance-after.json). The checker’s changed
numbers and new permissions are these authorized changes, not stylistic guesses.
The three selected sites are existing node IDs; no place name or elevation was added.

### 確認の記録

- 書き手・読み手・場面: 書き手: 決めていない／読み手: 決めていない／場面: ゲーム内の説明と仕様書（推定）
- 実行した検査: lint、diff、資料との照合、最終稿の照合。Both CLI runs exited 0; both final verifications matched their recorded hashes. Records are in [yomiyasu/](yomiyasu/).
- 実行しなかった検査: なし
- 硬化の検査: 候補なし
- 勢いの検査: 候補なし
- 見直し候補: Game copy 原文 8件 → 最終稿 10件; SPEC 原文 10件 → 最終稿 11件（件数は点数ではない。増減は読みやすさの良し悪しを示さない）。
- yomiyasu-check: executed via=verify run=20261116T102630Z-98736252 attempt=2 final=sha256:5598f81329c3 mode=rewrite doc_type=manual checks=lint,diff,materials meaning_risk=1 replay=skipped
- yomiyasu-check: executed via=verify run=20261116T102630Z-5268f6b6 attempt=1 final=sha256:409702f8d4e6 mode=rewrite doc_type=formal checks=lint,diff,materials meaning_risk=13 replay=skipped
