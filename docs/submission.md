# App Store text and answers

Single source of truth for everything entered into App Store Connect. No version is submitted for
review without the owner's explicit go (D23).

Field limits: name 30, subtitle 30, keywords 100, promotional text 170, description and What's New
4000 characters. One Apple help page counts keywords in bytes, but the field counts characters: on
2026-12-31 it took the whole Korean list, 59 characters and 143 bytes.

**On the store now:** 1.1 (43), in Korea and the United States since 2026-12-19. 1.0 opened on
2026-11-19. The text of 1.1 is in this file's history before 2026-12-29. What is marked 1.2, in a
heading or a table row, is entered in the draft below and not on the store.

## App record

| Field | Value |
|---|---|
| Name (Korean) | Glass Table |
| Name (English metadata) | From 1.2: **Glass Table: Learn Poker** (D90). On the store now: Glass Table |
| Primary language | Korean |
| Bundle ID | com.michaelju.glasstable |
| SKU | glass-table-ios |
| Price | Free |
| Availability | Korea and the United States |
| Category | Education (primary), Games – Card (secondary). Swapping the two is on hold (D90) |
| Support URL | https://mhju0.github.io/glass-table/support.html |
| Privacy policy URL | https://mhju0.github.io/glass-table/privacy-policy.html |
| Copyright | 2026 Michael Ju |

## The draft of 1.2

Version 1.2 is saved in App Store Connect since 2026-12-31. Its status there is "Prepare for
Submission": it has no build, and nothing was sent to App Review. It holds the names, texts and
review notes marked 1.2 below, the 28 pictures, and the release option "Manually release this
version". Read back through Apple's API on the same day: every text equals this file (the review
notes without the line breaks inside a paragraph), every picture is the same file in the same order,
and 1.1 did not change.

What is left:

1. **Build:** the newest one that was tried on a phone.
2. **Age rating:** Apple's two new questions, see [below](#age-rating-as-entered).
3. **"Add for Review":** the owner's go (D23).
4. **After approval:** the release by hand. The owner picks the day, to file GRAC's content-change
   report for the new build (D59).

If a text here changes before then, change it in the draft too.

## Entering a version

A name changes only with a new version ([Apple's table of editable properties][editable]). Apple
asks for the role Account Holder, Admin, App Manager or Marketing.

[editable]: https://developer.apple.com/help/app-store-connect/reference/app-information/required-localizable-and-editable-properties/

1. **Version:** Distribution, the + beside iOS App, the number. Apple copies the texts and pictures
   of the version on the store into it, so replace every field named below.
2. **App Information, once for each language:** name and subtitle. Save. The category, the age
   rating and the privacy answers stay as they are; the tables here show them. If Apple has added a
   question to the age rating, answer only that one ([below](#age-rating-as-entered)).
3. **Version page, once for each language:** promotional text, description, keywords and What's New.
   Save.
4. **Pictures, once for each language:** they are not in Git, so make them first
   ([below](#screenshots-for-12)). On the version page, "View All Sizes in Media Manager" opens both
   sizes. Remove the old pictures. Add the seven files of `docs/store-assets/medium/` whose names
   start with the language (`ko-` or `en-`) to the medium display, and the seven with the same names
   in `docs/store-assets/large/` to the large one. Seven files at once keep their order, and pictures
   are saved without a click on Save.
5. **Version page, once:** the review notes, the build, and the release option "Manually release this
   version", so that the owner picks the day. Save.
6. **Stop there.** "Add for Review" is the owner's go, and it stands right beside Save.

After every reload the page is back on Korean, so look at the version and the language before
each entry. "Preview", in the pictures' panel, shows the product page and the search result.

**Still a proposal: more English storefronts** (Canada, United Kingdom, Australia, Singapore, New
Zealand). They can be added at any time. Each needs its own check of the simulated-gambling rules
first.

## Korean (primary) metadata for 1.2

**부제 (subtitle):** 홀덤 배우기, 포커 족보부터 확률까지

**프로모션 텍스트:** 포커 족보를 몰라도 괜찮아요. 짧은 레슨으로 배우고, 컴퓨터 상대와 바로 한 판 쳐 보세요. 끝까지 갔는데 졌다면, 보드를 다시 깔아서 같은 패로 몇 번이나 이기는지 세어 볼 수 있어요.

**키워드:** 텍사스,초보,룰,연습,입문,규칙,공부,승률,팟오즈,아웃,시작패,차트,레인지,핸드,올인,블러프,레슨,오프라인

**설명:**

포커 족보를 몰라도 시작할 수 있어요. 무료이고 광고도 없어요. 짧은 레슨으로 배우고, 바로 한 판 쳐 볼 수도 있어요.

한 단계씩 배우기
누가 이겼는지 가리는 법부터 콜할지 폴드할지 정하는 법까지, 14개 단원에 짧은 레슨 97개를 담았어요. 레슨마다 예제를 먼저 보여 주고 문제를 내요. 답하면 왜 그런지 바로 설명하고, 틀린 문제는 끝에 한 번 더 내요. 레슨은 순서대로 열려요. 몇 개 틀려도 괜찮으니 내 속도로 이어 가세요.

바로 한 판 치기
컴퓨터 상대를 한 명부터 세 명까지 골라 연습용 칩으로 쳐요. 빠른 게임은 길어야 10핸드예요. 상대가 따르는 규칙은 모두 볼 수 있고, 누가 어떤 스타일인지는 치면서 알아내요.

내 핸드 돌아보기
내 선택을 초보자 차트와 비교하고, 한 번 더 볼 만한 핸드는 표시해 줘요. 쇼다운까지 갔다면 보드를 다시 깔아 같은 패로 몇 번이나 이기는지 볼 수 있어요. 플랍부터는 나올 수 있는 보드를 하나도 빼지 않고 세어요.

오늘의 한 판
하루에 한 문제, 모두에게 같은 핸드가 나와요. 레슨에서 콜과 폴드를 배우면 열려요. 콜할지 폴드할지 정한 뒤 답은 빼고 친구에게 보낼 수 있어요. 며칠 쉬어도 잃는 건 없어요.

필요한 것만 담았어요
• 계정, 광고, 앱 내 구입이 없고 사용 기록도 모으지 않아요.
• 인터넷이 없어도 모두 쓸 수 있어요.
• 한국어와 영어를 언제든 바꿀 수 있어요.
• 기록은 내 기기에 저장돼요. 파일로 내보내고 다시 가져올 수 있어요.

실제 돈이나 경품을 걸지 않아요. 칩은 연습용이라 사고팔거나 현금으로 바꿀 수 없어요. 연습 테이블에는 가상 베팅이 나와요. 이 앱은 실력이나 수익을 보장하지 않아요.

## English (U.S.) metadata for 1.2

**Subtitle:** Texas Hold'em, step by step

**Promotional text:** New to poker? Learn in short lessons, or play the computer right away. Lost a showdown? Run the board again and count how often your hand wins.

**Keywords:** holdem,rules,beginner,hand,rankings,practice,trainer,lessons,odds,outs,how,play,offline,chart,ranges

**Description:**

You don't need to know the hand rankings to start. It's free, with no ads. Learn in short lessons, or jump straight into a hand.

Learn step by step
97 short lessons in 14 units take you from telling who won to deciding whether to call or fold. Each one shows an example, then asks questions. You see the reason after every answer, and missed questions come back once at the end. Lessons open in order. A few misses won't hold you back, so go at your own pace.

Play a hand right away
Play one to three computer opponents with practice chips. A quick game lasts up to 10 hands. You can read every rule your opponents follow. Working out who plays which style is up to you.

Look back at your hands
Your choices are compared with a beginner chart, and hands worth another look are marked. After a showdown, Run it again deals the rest of the board once more and counts how often your hand wins. From the flop on, it counts every possible board.

Today's hand
One question a day, the same hand for everyone. It opens once your lessons reach calling and folding. Call or fold, then send it to a friend without the answer. Skip a few days and you lose nothing.

Only what you need
• No account, ads or in-app purchases, and no usage tracking.
• Everything works offline.
• Switch between English and Korean at any time.
• Your progress is saved on your device. Export it as a file and import it again.

No real money and no prizes. Chips are for practice and can't be bought, sold or cashed out. The practice table includes simulated betting. The app doesn't promise skill or winnings.

## What's New in 1.2

Covers the TestFlight builds of 1.2, from 44 on. None of them was on the store.

**한국어**

보드를 다시 깔아 볼 수 있어요
쇼다운까지 간 핸드라면 프리플랍, 플랍, 턴부터 남은 카드를 다시 깔아요. 같은 패로 몇 번이나 이기는지 세어 보세요.

한 번 더 볼 만한 핸드를 표시해 줘요
핸드 기록과 게임 돌아보기가 읽기 쉬워졌고, 결과는 테이블에서 바로 보여요.

어디까지 왔는지 그림으로 보내요
단원을 하나 마칠 때마다 14장 중 한 장이 뒤집혀요. 그 그림을 친구에게 보낼 수 있고, 오늘의 한 판은 답을 빼고 보내요.

글을 처음부터 다시 다듬었어요
레슨, 용어집, 공부 방법을 한국어와 영어 모두 읽기 쉽게 고쳤어요. 레슨에서도 카드는 내가 고른 펠트 위에 놓여요.

작은 아이폰에서 가려지던 가격과 내 카드도 잘 보여요.
과정 목록을 스크롤할 때 레슨이 열리거나, 밀어서 뒤로 갈 때 답이 눌리던 문제를 고쳤어요.
선택 공부에서 눌러도 열리지 않던 레슨이 이제 열려요.
앱을 닫았다 열어도 답한 문제의 카드가 그대로예요. 숫자와 어긋나던 설명도 바로잡았어요.

**English**

Run it again
After a showdown, deal the rest of the board again from preflop, the flop or the turn, and count how often your hand wins.

Hands worth another look are marked
Hand history and game reviews are easier to read, and results now show right at the table.

Show how far you've come
Each unit you finish turns over one of 14 cards. Send the picture to a friend, or send today's hand without the answer.

Clearer words everywhere
Lessons, the glossary and the study guide were rewritten in English and Korean. Lesson cards now lie on the felt you picked, too.

On smaller iPhones, the price and your own cards are no longer covered.
Scrolling the course list no longer opens a lesson, and swiping back no longer counts as an answer.
Lessons in Extra study that wouldn't open now do.
An answered question keeps its own cards after you reopen the app, and explanations now match their numbers.

## Age rating, as entered

Entered on 2026-11-12, approved with 1.0 and 1.1, read back on 2026-12-31. A new version keeps
these answers. Leave them as they are (D58).

| Question | Answer | Rationale |
|---|---|---|
| Violence (cartoon/realistic), horror, sexual content, nudity, profanity, drugs/alcohol/tobacco, medical info | None | Absent from the app |
| Simulated Gambling | **None** | As clarified by App Review. The review notes describe the virtual-chip table |
| Real-money gambling / contests | No | Free study tool, no money in or out |
| Unrestricted web access | No | Only fixed policy/support destinations; no unrestricted browser |
| User-generated content / communication | No | None |
| In-app purchases | No | None |
| Age override | **18+**, and **19+** in Korea with the RCN `CC-NM-261105-006` | The app is for adults, and GRAC rated it 청소년이용불가 · 사행성 on 2026-11-05 |

**Two questions are still open** (read back on 2026-12-31): Shared Location, and Dating and
Relationships. Apple's [news of 2026-11-02][descriptors] asks for both with the next app update, and
for every app by 2027-01-12. The notice in App Store Connect asks for them only from 2027-01-15, or
once another answer changes. Answer both with No before 1.2 is submitted: the app has no location
access, no profiles and no chat. Change no other answer on the way, and check before saving that
Simulated Gambling still says None and both overrides still stand.

[descriptors]: https://developer.apple.com/news/?id=yxkh08us

The overrides give 18+ worldwide and 19+ in Korea; the answers alone would give a lower rating.
App Store Korea users see the GRAC launch notice and Settings → 등급 정보 (D59).

If the app changes so that an answer no longer fits, use the live [Apple questionnaire](https://developer.apple.com/help/app-store-connect/manage-app-information/set-an-app-age-rating)
and the [current regional definitions](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions).
Do not pick an answer to reach a lower rating. The educational purpose is no reason for one.

## App Privacy (nutrition label)

**Data Not Collected** — answer "No, we do not collect data from this app."
There is no automatic progress transmission, networking SDK, analytics or account.
The user can deliberately export a backup through Files or compose feedback in
their mail app. The privacy manifest declares no tracking or collected data and
lists UserDefaults and system boot time as locally used required-reason APIs.
Validate the signed archive's privacy report before uploading.

## Review notes for 1.2

Glass Table is a free study tool for No-Limit Hold'em with complete Korean and
English interfaces. It is written for adult beginners and is not child-targeted.

- No real-money gambling, no purchasable currency, and no prizes. Learn is a path
  of 14 units with 97 short lessons, plus optional lessons and the older skill
  practice under Extra study. Play is a practice table with virtual chips against
  one to three computer opponents, where the player can fold, call or raise, and a
  separate 1:1 exercise grades decisions. Both depict simulated betting and were in
  1.0 and 1.1. The age-rating answers reflect the previous App Review clarification,
  with an adult age override.
- Fully offline: no account, no login, no in-app purchases, no ads, no data
  collection. A finished unit and the daily hand can be shared as a picture through
  the system share sheet. The picture is made on the device.
- No demo account is needed. Lessons on the path open one after another as each
  is finished; one of them, comparing pairs, asks for 6 of 8 correct answers.
  Play and Extra study are open from the start, except "Follow a practice hand",
  which appears after the unit "Count chips" on the path.
- The app may ask for a rating with Apple's own request, at most once for each
  version, on the Learn or Play screen after a finished unit or skill check, or a
  second finished quick game.
- Korea: rated 청소년이용불가 (19+) by GRAC, RCN CC-NM-261105-006. On the Korean
  storefront the app opens with GRAC's rating notice for three seconds and shows
  the rating table in Settings → 등급 정보. Other storefronts see neither.
- Preflop grading uses published training charts. Postflop EV in the heads-up
  exercise uses a disclosed checkdown approximation. After a practice hand the
  review compares preflop choices with a beginner chart and the price of a call
  with the cards that were shown. It gives no EV grade for each action. This is not
  a solver or a live-play assistant.

## Screenshots for 1.2

Seven pictures for each language, in two sizes. App Store Connect requires a set for the medium
iPhone with Dynamic Island (1206×2622); the large set (1320×2868) covers the bigger phones. From
April 2027 every submission also needs pictures for iPhone Duo ([release notes][duo], 2026-10-05).
Each picture is one real app screen on the app's own felt, under a two-line caption in
Pretendard. Captions and screens are listed in `tools/store-pictures/captions.json`.

[duo]: https://developer.apple.com/help/app-store-connect/release-notes/

```sh
tools/store-pictures/make.sh          # captures both languages and sizes, then composes
```

The result goes to `docs/store-assets/{medium,large}/{ko,en}-0[1-7]-*.png`. Git ignores that
folder: 28 pictures are 21 MB, and the tag of a build makes them again. Make the set again
after any change to one of the seven screens, and read every picture before it is entered: on a
new simulator iOS can lay a banner of its own over the app, as it did over two on 2026-12-31.
The demo launch skips the Korean rating notice.

## Before each submission

- The build is VALID in TestFlight and the owner has used it on a phone.
- What's New covers every build since the version that is on the store.
- The screenshots, the review notes and the description name the same things as the app.
- The owner files GRAC's content-change report for a changed build (D59).
- Another storefront needs its own check of the simulated-gambling rules first. The EU is
  deferred (owner, 2026-09-18).
- A purchase would change the price, the privacy answers and the review notes together. None is
  planned before the business registration in [`ROADMAP.md`](ROADMAP.md).
