# Japanese game copy review

The event messages, revised mat description, title/subtitle, and mountain-record
wording were read against SPEC and the Run 2 directive before insertion. The
complete extracted inventory contains 266 Japanese entries. Run 1 evaluation
sentences were retained. `python3 tools/extract_copy.py --verify` compares the
inventory with shipped JSON, including both new mountains.

### 変えたところ

- Removed the pause comma after 「以後の下り移動は」 in the knee notification.
- Added the ten event messages and condition labels using SPEC's effects and
  thresholds. Updated the mat description to the directive's two protections.
- Removed prototype/locked-mountain/audio-setting copy and made the recorded
  mountain names depend on saved return records.

### 残したAIっぽいところ

- All seven lint candidates use 「体温」 literally as a status or bodily condition.
- Contextual 「この区間」 refers to the current movement segment. Guidance such as
  「下山や酸素の使用を検討してください」 intentionally addresses the player.
- The full-inventory comparison reports 44 meaning-review candidates. Twenty-two
  are array indices in extraction identifiers treated as citations; twenty are
  new JSON/file identifiers absent from the prose materials. They are metadata.
  The added threshold 30 matches SPEC §3.6. 「半減します」 describes the requested
  mat effect rather than a promise by the writer. These were reviewed manually.

### 事実の確かめ

- SPEC §9 supplies rockfall 8, crevasse 15/half progress, avalanche 24 hours,
  spoilage one meal, and knee pain +3 after six descent hours. SPEC §3.6 supplies
  the temperature-30 movement restriction. The event text uses those values.
- The directive supplies the title, subtitle, no-audio decision, and mat effects.
  SPEC §8 supplies new mountain/node names and segment hazards.
- Ground-cooling magnitude and eligible non-camp lodging sites are absent from
  those materials. Their implementation/acceptance limits remain explicit in
  REPORT.md. Copy review does not resolve these design gaps.

### 確認の記録

- 書き手・読み手・場面: 書き手: 決めていない／読み手: 決めていない／場面: ゲーム内の案内と行動ログ（指定）
- 実行した検査: lint、diff、資料との照合、最終稿の照合。
- 実行しなかった検査: なし。
- 硬化の検査: 候補なし。
- 勢いの検査: 候補なし。
- 見直し候補: 原文 6件 → 最終稿 7件（件数は点数ではない。増減は読みやすさの良し悪しを示さない）。
- yomiyasu-check: executed via=verify run=all-copy attempt=2 final=sha256:bc24a3c9dd8f mode=rewrite checks=lint,diff,materials meaning_risk=44 replay=skipped

The checks record execution and equality to the reviewed files; they do not prove
semantic correctness or constitute a readability acceptance. Detailed evidence
is in `yomiyasu/runs/all-copy/`, `events/`, and `mat-copy/`.
