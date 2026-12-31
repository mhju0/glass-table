# Glass Table: roadmap

> Rewritten 2026-12-28, after 1.0 (2026-11-19) and 1.1 (2026-12-19) reached the App Store in
> Korea and the US. The release plan that led there, phases 0 to 4, is this file at
> [`0689b94`](https://github.com/mhju0/glass-table/blob/0689b94/docs/ROADMAP.md); the plan
> before it is archived at
> [`f5c5e22`](https://github.com/mhju0/glass-table/blob/f5c5e22/docs/handoff-archive/2026-09-25-roadmap-before-release-plan.md).
> Why each choice was made: [`decision-history.md`](decision-history.md) and
> [`decisions.md`](decisions.md).

**Goal (owner, 2026-12-28): a mainstream app with a place in the App Store's top 100.** A new
player should understand the first minute, want a second day, and be able to send the app to a
friend. The thesis does not change: honest numbers, published rules, no pressure.

Code alone does not reach a chart. Every storefront has its own charts, and in all 30 category
charts read on 2026-12-28 apps appear only under their primary category. The category, the
words people search for, the screenshots and the first ratings decide whether anyone sees the
app at all, so the store page is part of the work.

## Now: 1.2

1. The build on TestFlight: *Run it again* (D84), results told on the table (D85), card
   questions on the felt (D86), and the first-day and sharing work that follows them.
2. The store page: English name, subtitle, keywords and captioned screenshots. All of it is in
   App Store Connect as a draft since 2026-12-31 ([`submission.md`](submission.md)), and the owner
   decides when it is submitted. Games as the first category is on hold (D90).

## Next

- Read App Store Connect Analytics and Xcode Organizer weekly (free, no code) and write down
  the questions they cannot answer. Search impressions and the page's conversion come first.
- One-time unlock, about ₩9,900 / $6.99, after Korean business registration. The owner
  registers (사업자등록), signs the Paid Apps Agreement and fills in the tax forms. No
  subscriptions, consumables or ads.
- MDF as a full slice, pot-relative EV-loss bands, pruning recovery copies.

## Later

- Home-screen widget. It needs an App Group, which means moving `progression.json`.
- More optional sounds, and `KO.wordJoined` for `Text` literals and button titles.
- In-app analytics, only for a specific question that Apple's own numbers cannot answer. It
  must land together with its privacy work: the "offline, no analytics" rule in `AGENTS.md`,
  the privacy policy, the App Privacy answers and anything told to GRAC. Options:
  [`records/2026-10-05-analytics-and-launch-services.md`](records/2026-10-05-analytics-and-launch-services.md).

## Still considered, not committed

Sit In Their Seat, Lab, a 6-max table, remote puzzle content, the 8-seat animated table. The
archived roadmap says why each is parked.

## Decided against

iCloud sync, Shortcuts, Spotlight, TipKit, Game Center, ads, subscriptions, an XP league or
chance rewards (D80). A mascot is deferred (D71).

## Still rejected

Multiplayer, real money, **purchasable chips (ever)**, iPad, Android, web, tournaments, rake,
a sizing slider, a backend or accounts, leagues, XP, hearts, highlighting the recommended
action, Dynamic Type card faces, translucent surfaces, GTO Wizard as the range baseline.
