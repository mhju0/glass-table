# Changelog

Notable changes to the Glass Table app. Format follows
[Keep a Changelog](https://keepachangelog.com/); versions are tagged
`vMAJOR.MINOR.PATCH` (TestFlight-only builds as `-beta.N`). Version 1.0 has been
on the App Store since 2026-11-19; dated entries below describe the app as it was then.

## [1.2] - TestFlight, not submitted to the App Store

### Fixed after build 47 (2026-12-31)
- The mail that "Send feedback" opens has an English subject in the English app. It was Korean
  in both languages.
- VoiceOver no longer stops at the empty line under the pot before anyone has acted, or at the
  icon beside the version number in Settings.

### Fixed (2026-12-31)
- On iOS 17, "Try one more hand" after the Showdown lesson did nothing. It opens the extra hand.
- Dates read like dates, "review Jan 14" and "1월 14일 복습", where some stood as 2026-12-31. A
  review most of a year away names its month and year.
- Texts made from a learner's own numbers take the same number of lines in both languages: a
  topic's next review, who paid and won how much in a pot, the skills that are due and how an
  earlier game ended. So do the way back to a hand review and a paragraph of "How this opponent
  plays".
- The dots of the learning journal stand under each other however wide the dates are.
- When no skill is due, Records says "right now" where it said "today": a skill can come due
  later the same day.
- The course review says "practiced", as the rest of the English app does.

### Added (2026-12-29)
- The first-run guide can end in a quick game: "Play a quick game first" sits under "Follow
  a hand" on its last page (D89).
- Finishing a unit of the path shows a picture of the path to share: 14 cards, turned over as
  units are finished. Today's hand can be sent to a friend as a question without its answer.
- Settings has "Rate on the App Store" and "Tell a friend". The rating request can now be
  reached from the path and from quick games: after a finished unit or a second full game,
  the next quiet home screen asks, at most once for each version.
- The rest card after 20 hands opens the hands of that visit that are worth another look.

### Changed (2026-12-29)
- Every lesson, screen, glossary entry and study-guide page was read again in both languages.
  Korean reads like Korean and not like a translation, English speaks to "you", and both say
  the same thing in the same number of lines, so switching language keeps a screen in place.
- The English app shows no Korean. Term chips there carry the English name alone.
- The study guide describes the course as it is now: the path of 14 units, lessons that open
  one after another even with a few misses, and what skill practice adds.
- Right and wrong answers are named the same way everywhere: "That's right" and "Not quite".
- "Run it again" is called "보드 다시 깔아 보기" in Korean.
- Cards lie on the learner's felt in more places: the first lessons, the worked examples, the
  course lessons, the questions of skill practice, saved answers and the "Why?" page of a
  hint. The 1:1 practice table and the previews in Play and Settings draw that same felt.
- A seat has one name everywhere, the one on the table ring, with its code beside it: "First
  seat (UTG)" to "Dealer (BTN)". Charts, results and the glossary called the same seats early,
  middle and late.
- The shared cards have one label, with the street after it ("Shared cards · flop"), and what
  an opponent can hold is always "Opponent's range".
- The hand history and a quick game's review share one list. Hands worth another look are
  marked, and a hand's review opens before its list of actions.
- Lesson and unit names are shorter, so each fits its row on one line in both languages.
- Skill stages read "Just started", "Getting familiar", "Strong" and "Mastered". Only the
  picture to share still says "Mastered in the app".
- The winning-card list always puts the count under the kind of hand, and a question's term
  chip and price key stay on one line.
- Reasons after an answer are one short sentence per line, with the result first.
- Progress shows its totals in the same two columns in both languages.
- The 1:1 practice table names the option that does "best on average" instead of a "model
  choice".

### Fixed (2026-12-29)
- In Korean, some term chips started about 20 points too far to the right and dropped their
  English name although there was room for it.
- A player's two cards show the higher card first everywhere. A question could show them one
  way and its worked example or its result the other.
- Some titles, notes and explanations broke differently in the two languages on an iPhone 17
  and other wide iPhones, although they matched on smaller ones.
- At the largest text size the label over a group of cards stays inside the felt. In English
  "Shared cards · river" ran across its edge.
- A loss is written with the same minus sign everywhere, and an estimate that starts below
  zero reads "−1 to 1bb".
- The first step of the pot-odds example says that calling costs as much as the bet, and what
  was in the pot before it.
- The hint card's second button at the table reads "숨기기" in Korean. "접기" is also what
  players say for folding a hand.
- Ending a game, or starting a new table over one, says where its finished hands go: "Game
  review" on Play. The dialogs sent people to a "History" that is not there.
- Under Extra study, tapping a skill lesson ahead of the suggested order did nothing. The
  question it should ask was tied to the Learn page, which the list covers. It now appears at
  the row, names the lesson to start with and counts lessons. The old text counted their
  steps, so ten earlier lessons would have read as 16. A "Go deeper" lesson no longer asks
  for lessons that a passed challenge has skipped.
- That question, the two that end or replace a game, and the messages about a file that could
  not be read or saved take the same number of lines in both languages. Replacing a game now
  says that the open hand is lost. It said that the hand ends.
- When saving fails, the notice about it stands above whichever page is open. The 1:1 practice
  table took no more actions and did not say why, the Play page showed the notice twice, and
  on the pages that Learn opens it covered the button that leads back.
- Importing a backup while the last save has failed says to save first. It said that progress
  had changed and asked for the file again, which failed in the same way.
- On iOS 17, a row close above the tab bar took no tap until the page was scrolled, such as
  "Graded 1:1 practice" on an iPhone SE. The room kept free for the bar was an inset of the
  scroll view, where iOS 17 passes no taps on. It is part of the page's content now.
- On iOS 17, a button close above the answer panel took no tap either, such as "Show chart" in
  "An opponent raised" on an iPhone 15. The panel can be dragged to fold its explanation, and
  iOS 17 gave that drag every tap within a fingertip of the panel.
- The answer panel folds and unfolds when it is dragged by its handle. The same touch also
  counted as a tap on the handle, which undid the drag.
- A swipe back from the left edge no longer presses the button beside it. On a question the
  page closed and the answer counted, and in a worked example the swipe went back two steps.
- In the first lesson, the strip at the left edge that swipes back lay over the start of every
  answer. A tap there works now.
- Scrolling the course list no longer opens a lesson. Since iOS 18, a slow scroll in a sheet has
  pressed the row it started on, and so did pulling the sheet closed. The other sheets, such as
  the hand chart and the learning guide, are safe from it too.
- On iOS 17, a tap that closes a menu no longer presses the button below it. Beside the table's
  menu it could confirm a raise, and beside a computer player's style menu it started the table.
- A swipe back beside the table's open menu closes the menu only. It closed the table as well.
- The how-to panel of a skill question gives one hint that fits the question on screen. It
  gave two that often said the same thing, and some spoke of a chart, a board or a second
  seat that was not there.
- A saved answer reads the same as it did right after the question, and it shows the cards it
  was asked on. In equity, combos, range notation and call or fold, an answer from a harder
  step could come back with other cards after the app had been closed.
- Worked examples and reasons agree with the numbers beside them. Reading an opponent's bet or
  check used to call the range stronger or weaker by its pairs alone. When pairs and strong
  hands move apart, both numbers are given instead, only the kinds of hand that are still
  possible are named, and a pair that lies on the board is said not to count.
- The two parts of a call's average value add up to the total shown, and the words beside the
  total follow it.
- When a call breaks exactly even, a call and a fold are both right. A session left open in an
  earlier version, where such a fold was marked wrong, now counts it as right. Two shares that
  differ no longer print as the same number.
- Counting outs no longer speaks of a flush where every flush card loses or ties. A hand that
  only the dealer seat opens is called that, and the small blind is no longer "too early" for
  it. The answer to a raise prints the chart's own limits.
- The worked example about seats never showed its answer. It does now.
- The worked example about answering a raise called the calling hands green. The chart draws
  them amber.
- The page after a lesson no longer moves when its picture to share arrives.
- The opponent page and a few other screens no longer draw some text in plain black.
- Rows that open to show more look the same everywhere: a bordered heading with a turning
  arrow. Inside lessons and sheets some had the system's plain black arrow.
- Charts in lessons and reviews fill the page. They stopped at one of four narrower widths.
  The range-reading chart stays smaller, so the whole comparison fits above the answer.
- "Gap to a better choice" shows the pot and the bet above the chart. They stood below it,
  under the answer panel.
- An answer button with a short name and its meaning, such as "3-bet" and "Raise again", puts
  the meaning on its own line, so both languages break in the same place.
- One action has one name in both languages. Charts, answers and results say "3-bet" where
  the English ones said "Raise again", an opening question is answered with "Open", and
  computer opponents are no longer "bots" on three pages.
- Seven small notes and labels are larger. None is drawn under 11 points any more.
- The worked example about reading a call compares the range with the player's average call.
  It used everything the player plays, so a range wider than usual was called narrower. Where
  the two numbers are equal it says so.
- "Pair or better" is one number everywhere. The answer and the bar beneath it could differ by
  one point, in about one range out of seven.
- When a royal flush beats a lower straight flush, the reason no longer says that both hands
  are a royal flush.
- Three labels in skill practice were wrong: hit frequency counted hands with a draw as "no
  pair", the minimum-defense formula named the bet where it divides the call, and blocker
  counts wrote the ten as "T".
- Suit symbols can no longer turn into colour emoji inside a sentence.
- After an opening question, the result says which seat opens the hand first, and calls the
  learner's seat what the question called it. It used to say "Open from late seats only", also
  for hands that the third or fourth seat opens.
- VoiceOver reads the unit with each number in a row of four answers, such as "9 cards".
- Two fold-out texts and two headings on chart pages no longer turn plain black in dark mode.
- Korean particles after a number or a card follow how it is read aloud: "A와 K", "10과 9".
- Bet explanations in the older skill lessons no longer call the opponent "the defender".

### Added (2026-12-28)
- **Run it again.** A finished showdown can be dealt out again from preflop, the flop or
  the turn. Every river, or every pair of turn and river, is counted exactly; from
  preflop the hand runs 1,000 times. It opens from the result and from the end of the hand
  review, says how often the hand wins and saves nothing (D84).

### Changed (2026-12-28)
- A finished hand is told on the table. Each seat names its own hand beside its cards, the
  panel's header says how the hand ended and what it won or lost, and the two buttons share
  a row, so the panel no longer covers the learner's own cards (D85). Between two hands of
  the same name the header says what settled it, such as "Your higher Q won it". Kings over
  queens name the kings, and a pot split by the shared cards says so. When more than one
  player is paid, it claims only the learner's part, such as "Won the main pot", or names
  the others.
- The panel keeps one height from the first decision to a plain result, so the table holds
  still. "Skip to result" stands where Hint was, and the rest card has the result's shape.
- The line "A result and a good decision are different things" left the result panel. The
  hand review still says it beside the choices.
- The shared cards on the practice table are as large as the learner's own. Call and raise
  buttons state their price in one line. Card backs have a cream margin.
- Card questions, the hand review, the river comparison and the first lesson lie on the
  felt the learner picked (D86).
- Reasons for a call or a fold are full sentences instead of a "vs" and an arrow, and say
  where the needed share comes from: "Calling costs 25% of the final pot."
- The Call button of a call-or-fold question carries its price, like the table's.
- A pot-size answer says what it is a share of: "75% of 29 is about 22 chips".
- The hint and the hand history give the share a call needs as a percentage, like the
  learner's own share beside it. The hint could show "1/4 of the pot" next to "33%".
- The hand history words an action like the table does, "Called 2" instead of "Called +2",
  so a plus sign there means chips won.

### Fixed (2026-12-28)
- Between two flushes the explanation no longer calls the deciding card a kicker. All five
  cards make a flush, so it compares them from the highest down.
- The first lesson says that a pair beats a hand with nothing. "A hand with no pair" was too
  wide: a straight or a flush has no pair either, and beats one.
- English counts of one read "1 chip", "1 player" and "1 answer" at the table, in
  explanations, in lessons and in the records.
- Bets that have been paid out no longer stay in front of their seats at the result.
- A hand won because the others folded says who folded, where the text size leaves room for
  it. In Korean it read as if the winner had folded.
- The cards lit after a showdown are the five the hand review counts. A nine in the learner's
  hand used to light up although the board already held one.
- The review of a quick game that was left early names the opponents' hidden styles.
- The three entrances on Learn line up when their labels differ in length.
- On an iPhone SE, card questions put both hands in one row and sit tighter, so the answer
  panel no longer hides the shared cards, the price or the learner's own cards. The practice
  table fits above its panel there, and an open hint or Raise keeps the learner's own cards
  in view.
- A seat that folded says so for the rest of the hand, on screen and to VoiceOver. The next
  street used to put its style back.
- The amber button at the end of a scrolling panel shows its whole lower edge.
- A seat that lost its last chips shows 0 until the next hand gives it new ones. It used to
  say "All in" after the hand was over.
- After a hand, the table shows the size of the pot that was won. It used to count down to
  "Main pot · 0, Total 0".
- "Pot breakdown" is offered after a hand with side pots, a split or an uneven all-in. It
  used to appear whenever a last bet came back because everyone folded.
- The hand history and the hand review call a fold 폴드 in Korean, like the table, and the
  history marks an all-in.
- In English on a narrow iPhone, the first question lays both answers out the same way. The
  second one used to put its cards underneath and look larger.
- The table guide, the Play rows and the felt list wrap to the same lines in Korean and
  English.
- Two shares that round to the same number keep the decimal that tells them apart in a
  call-or-fold answer and in the hand history. Both could read "25%".
- The hand history draws its chance bar only when a chance is known. An unknown one looked
  like 0%.
- An empty lesson track in Progress looks empty. The rules in Records run the full width in
  Korean too.

### Fixed after build 44 (2026-12-28)
- At the largest text sizes the result, the rest card, an open hint and Raise show their
  scroll bar for a moment, because their buttons can start below the edge of the panel.
  Build 44 asked for it while the panel was still growing, so it did not appear.
- The table's title no longer splits "20번째" over two lines on a small iPhone with the
  largest Korean text.

## [1.0] - on the App Store since 2026-11-19

### Changed — beginner release, pot lessons and bilingual copy (2026-09-24)
- Rebuilt the pot lessons and added light, dark and system appearances; the defend chart keeps its contrast in light mode.
- Delivered offline beginner learning and four-player practice against computer opponents. Opponent choices stay in place, with details in a sheet.
- Moved Settings into the bottom navigation and kept equity cards visible above the answer sheet on compact screens.
- Fitted Korean and English copy to the same number of lines at the default text size, including all eight start-guide pages (75 strings). The rule is recorded in `DESIGN.md`.
- Korean no longer wraps between a number and the syllable after it, such as "100 / 핸드" or "9% / 를".

### Changed — research-led learning and Warm interface (2026-09-14)
- Rebuilt Today around one recommended lesson or a review of up to five due concepts; simplified the course, records, walkthroughs and table flow.
- Added an eight-part start guide with retrieval questions, poker foundations, model assumptions and a continuing study path.
- Added minimum defense frequency as the ninth unit, preserving every existing node ID and progress schema.
- Separated lesson completion from per-concept proficiency. Mixed checkpoints are balanced and deterministic; mastery requires fresh perfect evidence after a delay.
- Save assessed answers when their explanation appears, including interval and EV questions. Advancing cannot record the answer twice; guided examples do not award assessed progress.
- Added large-text scrolling layouts, visible slider adjustment buttons, higher-contrast secondary text and reduced-motion-aware press feedback.
- Added a privacy manifest, bundled font license and revised distribution preparation notes. At that point no App Store submission had occurred.

### Changed — grading stopped computing the same answer twice (2026-08-09)
- **`gradeHitFrequency` built the range's distribution twice** — once through
  `pairOrBetterPct` and once for the sentence — which was half the cost of
  grading the drill: 145µs → 78µs.
- **`gradeActionRead` narrowed the range twice** the same way (120µs → 80µs), and
  **`ActionReadSpotGenerator` narrowed it twice per rejected candidate**, asking
  the spot for its percentage and then for its combo count: 85µs → 44µs.
- The 액션 리드 walkthrough read `full` once per bar and again for its closing
  line; 118µs → 84µs.
- Output is unchanged, and checked rather than assumed: 1,000 generated spots
  across 40 seeds, their narrowed distributions to twelve decimals, 6,000 grades
  with their Korean text and 10,000 walkthrough beats are byte-identical to the
  previous build. So are all 58 swept screens bar the showdown fade-in.

### Changed — drill screens stopped recomputing per render (2026-08-09)
- **A `spot` held in a computed property regenerated itself on every read**, and a
  `body` reads it five to nine times. The generators are not cheap — 액션 리드
  narrows a range per attempt and EV 손실 prices an equity per candidate — so
  each render ran the whole rejection loop again, on the main thread. Bound once
  per render instead: 액션 리드 769µs → 86µs, EV 손실 758µs → 153µs, 콜/폴드
  178µs → 36µs, 아웃 135µs → 45µs (release; a debug build is worse).
- **레인지 어드밴티지 built both bucket bars inside `body`**, so two passes over a
  range's combos ran on every render while the reveal was up. They depend only
  on the spot, so they now come back from the same detached task that already
  samples the equity — off the main thread, once per spot.
- **레인지 리드's chip row cut a fresh range per chip.** `isSaturated(atWidth:)`
  builds a `shaped(width:)` internally, and the row asked it up to eight times a
  frame while the width slider moved. One cut is now shared across the row
  (`isSaturated(in:)`): 451µs → 57µs per frame.
- No visual change: 56 of 58 swept screens are pixel-identical to the previous
  build, and the two that differ are a card fade-in caught mid-animation, which
  reproduces run-to-run on an unchanged build.

### Changed — engine performance (2026-08-08)
- **`madeHand` was 5× more expensive than the evaluator it wraps** — 5.4µs
  against `evaluate7`'s 1.0µs. `straightCompletingRanks` asked "does this
  complete a straight" once per rank, and each ask built a fresh array and a
  fresh `Set`; `drawOrAir` then read only `.isEmpty` off the list it allocated.
  Straight detection is now five `AND`s on a rank bitmask, and the bucket
  classifier is allocation-free: **47× on a flop, 15× on a river**.
- **`eval5` packs rank multiplicities four bits at a time into one `UInt64`**,
  which retires the 15-slot scratch buffer, its zeroing loop, and the
  52-iteration tiebreak sweep (now one mask per multiplicity). `evaluate7` 2.9×.
- **`exactEquityHeadsUp` built a deck it could not use on a complete board** — a
  9-card `Set` plus a 52-card filter, to set up two evaluations. That is the
  path `equityVsRange` walks once per villain combo, and hero's key is constant
  across them besides. River hand-vs-range **12×**.
- The Monte-Carlo paths reuse their card buffers instead of allocating three
  arrays per iteration; `rangeEquity` no longer rebuilds a 48-card pool per
  sample, ×8,000. `rangeEquity` 2.6×, `rangeOnBoard` 11×.
- Same algorithm and the same integer keys throughout — only constant factors
  changed. The release gate proves it: **92 engine tests 284s → 128s**, 316
  drills tests 4.8s → 0.7s, none of them touched.

### Fixed — accessibility (2026-08-07)
- **Card ranks truncated to "…" at the accessibility text sizes**, because the
  face used a Dynamic-Type font inside a fixed card frame. 쇼다운 asked who won
  above nine blank cards and the table could not be read — the app was
  unplayable at exactly the settings that ask for help. Card faces now opt out
  of scaling (`GT.fixed`); VoiceOver already announced each card and still does.
  Scaling was never an option: five cards at 3× need ~715pt of a 393pt screen
  (decisions.md §H).
- The drills' 자리 strip and the table's 스트리트 strip stop scaling at
  `.xxLarge` instead of breaking `UTG+1` across three lines — both are one-row
  diagrams that only work whole.

### Changed — UI review pass (2026-08-07)
- **테이블 actions are priced and separated by kind.** Fold / call / raise were
  one string each at one weight; the verb now sits over the amount in tabular
  digits, so the three prices form a column. A 3pt rule under each marks *what
  kind of money* it commits (gold call, green wager, neutral fold) and
  deliberately never marks which is better — the screen grades that choice.
- **The reveal leads with the lesson.** "최선은 폴드" moves from 12pt grey to the
  headline and the severity becomes a pill; the EV loss now sits in a two-row
  comparison against the best line, so −4.1bb is a subtraction the user can
  check rather than a verdict.
- **Three screens stopped stacking from the top.** 테이블, the 천천히 walkthrough
  and `DrillShell` (shared by all 18 drills) pinned their content to the
  viewport height, so the slack that used to pool as bare felt above the sheet
  — measured 18–41% of the screen — is now distributed around the content.
- **팟 moved to the board** as a proportional 팟/콜 strip with the division
  spelled out. It also rounds to printed precision *before* dividing; the old
  arithmetic printed 13.1 + 5.6 under a total of 18.8.
- **길 inverted its weight.** A cleared node was the brightest, largest thing on
  screen while the next step was a hollow ring. Cleared nodes are now small mint
  discs on a continuous rail, only the live node keeps the full badge and a
  glass card, mastery moved into chips, and unit headers gained a progress bar.
  The serpentine indent is gone — it read as a dependency tree, and a unit is a
  sequence.
- **The streak is drawn with SF Symbols**, not 🔥/🛡 — the last two emoji used as
  icons anywhere in the app.
- Tab-bar clearance is one `@ScaledMetric` safe-area inset instead of four
  copies of `.padding(.bottom, 96)`.

### Added — the revamp (branch `revamp/r1-progression-shell`, 2026-08-03/04)
- **Progression shell (R1)**: the app became a course. Three tabs — 오늘 (one
  next step, daily set, calibration), 길 (a linear path of units and boss
  nodes, FSRS-scheduled review), 기록 (mastery per concept, calibration detail).
  Every new concept opens with a 천천히 walkthrough (보여주기 → 함께 풀기 → 혼자),
  estimation drills collect a point + 90% interval scored by the Winkler rule.
- **Charts (R2)**: 레인지 표기법 and RFI 차트 drills; derived 8-max opening
  ranges with the derivation and benchmarks disclosed in-app.
- **Range read (R3)**: 레인지 리드 — width + shape read of an archetype's
  action, graded by combo overlap, revealed as a two-channel comparison grid.
- **Board texture (R4-S1)**: 히트 프리퀀시 and 레인지 어드밴티지 — what share
  of a range hit the flop, and whose range a flop favours, as stacked bucket
  bars over an exact combo-level classification.
- **EV-loss grading (R4-S2)**: 「EV 손실」 — a river call scored by what it cost
  in bb against a *stated* range, decisions.md §D bands (최선/부정확/실수), and
  기록's rolling per-hand EV loss.
- **Postflop policy (R4-S3)**: 「액션 리드」 — each archetype's postflop play as
  a printable bucket table, deterministic so an observed bet or check inverts
  into the exact surviving range, shown as before/after bars.
- **테이블 (R4-S4)**: fourth tab. A whole heads-up hand against a chosen
  archetype, every postflop decision priced off-thread under the disclosed
  checkdown model, summary showing net result and EV burned side by side.
- **Hero preflop (R5)**: the table deals any two cards; fold/call/3-bet is
  graded against a derived defend chart (3벳/콜 bands scaled to the opener's
  width), with the three-band grid one tap away. The bot answers 3-bets with a
  character-scaled top slice of his opening range and never 4-bets (stated).
- **디펜드 차트 drill (R5b)**: unit 8 trains the same chart the table grades
  with; ordinal three-way grading (one band off = 근접).

### Changed — the revamp
- Glass became an opaque colour and the app pinned to one (dark) appearance:
  every surface boundary now clears WCAG 1.4.11's 3:1, measured off real
  screenshots (decisions.md §G has the numbers and the reasoning).
- Nav-bar controls are drawn by the app (chevrons, not words), replacing the
  iOS 26 Liquid Glass capsule that re-tinted while sheets settled.
- The M1 per-drill home is replaced by the path; 자유 연습 keeps every drill
  reachable without limits.

### Added
- Home redesign: felt-gradient backdrop, serif masthead with suit rules,
  drill grid with per-mode explanations (2026-07-23)
- 설정 screen (용어집/통계/개인정보 처리방침/버전), plus 첫 핸드 다시 보기
- 첫 핸드: first-run onboarding as one authored hand (AhKh vs QsQd on
  Qh7h2s3c) that asks each of the five drills' own questions in the order the
  hand asks them, guess-before-explanation throughout. Auto-plays once on first
  launch, skippable at any beat, re-enterable from home and 설정. Replaces the
  3분 시작 가이드 text screen (2026-07-25)
- Every drill header carries a permanent one-verb subtitle, and every reveal a
  용어 chip that opens the glossary scrolled to that drill's term
- Outs reveal leads with the natural frequency (남은 44장 중 7장), rule-of-2
  percent subordinate and labelled 근사

### Changed
- New app icon: 4×4 equity-heatmap range grid with the four suits on the
  pair diagonal in card colors (replaces the percent-on-disc mark, 2026-07-24)
- Drill sessions resume where you left off (`progress.total`) instead of
  repeating spot 0 every visit
- 콜/폴드 answer buttons are equal weight (no visual bias toward calling)
- MDF reveal now derives the formula instead of asserting it: alpha = 100 − MDF
  is villain's bluff break-even, so the explanation says whose price it is
- Every reveal opens with a verdict banner instead of a small pill beside grey
  text: 정확 collapses to one number, 근접/빗나감 expand to 내 답 → 정답 with the
  gap named (2 차이 / 8%p 차이). Icon (✓ / ± / ✕), text, structure and color all
  carry the result, so it survives greyscale and color blindness. Band inks
  darkened to reach WCAG AA on their own tints (they measured 3.08–4.17:1)
- Portrait-only; consistent hidden toolbar backgrounds; 🔥 shows only with a
  live streak everywhere

### Fixed
- Card labels never wrap rank/suit vertically and never touch the card edge
