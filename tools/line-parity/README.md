# Korean/English line parity check

Measures the bilingual line parity rule in `DESIGN.md` on real app screenshots.
Run from the repo root on macOS with Python 3.

1. Capture both languages at the default size on a compact phone:
   `GT_SIM="iPhone 12 mini" GT_APPEARANCE=light GT_LANGUAGE=ko GT_CONTENT_SIZE=large tools/uisweep.sh`,
   then again with `GT_LANGUAGE=en` and `--no-build`. Add `--screen NAME` to check a few screens.
2. Build the Vision OCR helper once:
   `swiftc -O tools/line-parity/ocr-lines.swift -o tools/line-parity/.build-ocr-lines`.
3. `python3 tools/line-parity/match.py <ko-dir> <en-dir> --json out.json`

It reports two things:

- **Layout.** For each screen, the text rows that sit at another height in the other language,
  and the rows whose text shares no edge and no middle. The last line of this part counts the
  screens where every row stays in place.
- **Copy.** For each Korean/English pair in the sources that is found on a screen in both
  languages: line counts, how full the last line is, and how far the two blocks end apart.

Screenshots show one state of a screen. Lesson texts, lesson names and skill practice are also
measured without a simulator, by `LessonLineParityTests` and `SkillPracticeLineParityTests` in
the Drills package. `FreeTableLineParityTests` in the app's tests does the same for the
practice table's hint and hand review.

History and the copy-fitting helpers used once in 2026-09: `docs/records/2026-09-23-consistent-learning-table.md`.
