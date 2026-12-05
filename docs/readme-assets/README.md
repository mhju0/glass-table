# README screenshot provenance

The README now shows two App Store screenshots dated 2026-12-03:
`store-learn-en-20261203.webp` and `store-table-en-20261203.webp`. Glass Table 1.0 has been
on the App Store since 2026-11-19. The notes below describe the four earlier `readme-0x` images,
which are kept for reference.

The four README images are unedited simulator screenshots of release tag
`v1.0-37` (`a61c513`), the source of TestFlight build 37. Later commits on `main`
change tests, reminders, equity-drill rendering and navigation-control shadows;
in these views only the control shadows can differ.
When they were captured, they were local repository updates, not a claim of App Store publication.

- Captured on 2026-10-26 with `tools/uisweep.sh` from a clean export of the tag.
- Device profile: iPhone 12 mini, disposable simulator, iOS 26.5 runtime.
- Public images use the normal `large` content-size category.
- Sweep directories were temporary and are not kept. Generated captures are not committed.
- These are seeded debug fixtures, not the owner's private progress or evidence
  that real users have achieved the displayed results.

| README image | Fixture | Language / appearance |
|---|---|---|
| `readme-01-learn.png` | `learn` | Korean / Light |
| `readme-02-opponent.png` | `opponent-details` | English / Dark |
| `readme-03-play.png` | `play-hand` | Korean / Dark |
| `readme-04-chart.png` | `table-chart` | English / Light |

See [the native delivery record](../specs/2026-09-23-beginner-native-release.md)
for the original capture set and remaining release gates.
