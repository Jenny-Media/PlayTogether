# 同桌纸牌 · Card Games

Open [PlayTogether.xcworkspace](../../PlayTogether.xcworkspace) and select
`CardGames` for iOS 17 or later. Regenerate at the repository root with
`xcodegen generate --spec Apps/CardGames/project.yml`.

| Scheme | Use |
| --- | --- |
| `CardGames` | App and UI tests with the `CardGames` plan |
| `CardGamesCI` | App, [CardKit](../../Packages/CardKit/README.md), Big Two, ChineseCards, shared room and access suites |
| `CardGamesPurchases` | Debug StoreKit catalog and the `CardPurchases` plan |

## Start a table

Choose 简体中文, 繁體中文, English or Español on first launch. Use the globe
on the home screen to change the language independently of Board Games
and the device. The [support and privacy links](../../Sites/CardGames/README.md)
on Home follow your chosen game language.

Tap the game name to choose from ten games. Big Two is the initial choice.
Star games to pin them. **Reorder** lets you drag games within either section,
even with no favorites. Unstarring a game returns it to its previous place.
Home and the waiting room share the same order. **Reset to Default Order**
keeps the stars and the selected game. With a seat filter, dragging and
resetting affect only the visible games. The seat filter counts
everyone at the table, including computer players. Choosing a game under a
filter sets that table size. Home remembers the last game and seat count.

Card Games suggests a nickname in your chosen language the first time you
play. Tap your name on Home, in Settings or before joining to edit it,
shuffle suggestions or choose a family nickname. Your saved nickname applies
when you host a new room or take a new seat. Returning to a reserved seat
keeps your original nickname. The apps keep their nicknames separate.

**Create Room** opens a waiting room for the selected game.
Share the QR, link or four-character code. In **Game and players**, select a
different game or reserve fewer human seats to fill the rest with computers.
The host and at least one guest must play. Changes keep the room code and
cannot remove a guest. When shrinking the room would displace a guest,
the remaining players move up in order and keep their reservations and
pending confirmations. Open **Custom rules** in the same editor for
one switch per title or two independent switches for Run Fast. A new room
always uses standard rules. **Reset to standard** clears just the rule
changes. Switching games also resets the rule choices.

The room advertises its game, seats and rule preset together. Standard
room IDs remain compatible with previous versions. A guest who cannot
interpret a custom preset cannot join it. To switch games or change rules,
all seated guests must be connected and able to confirm the change.
The host must wait for each confirmation, including after a reconnect.
Changing only the number of players leaves confirmations intact.

**Join Room** opens the free nearby browser directly. Check your nickname,
scan the QR, enter the code or choose a nearby table. Check the advertised
game, seat counts and each custom setting before joining. **Rules and scoring**
opens the complete active rules from the preview, lobby or table. If the host
changes the setup during preview, Join shows the updated settings for
confirmation. Another change closes that confirmation. Tapping Join on an
outdated listing returns to the latest preview if a seat is open or reserved
for that guest, even after relaunch. If the room is full or the
remaining seats are reserved for others, the guest sees the rejection.

A guest can reconnect automatically while their seat is reserved. After
release, a current guest must preview the table and tap Join again. Older
Big Two guests cannot distinguish a new Join from a retry, so the host
must approve their seat request. A change to the advertised setup cancels
that request. When names overlap, use the seat numbers to identify players.

A host save with pending rule confirmations or released seats requires
a current build to restore it. A deal, saved hand and rematch all keep their
original rules. **Game and players** is available only before the first
hand, even if a rematch returns to the lobby to wait for a guest.
Start a new room to change a running series.

Replacing a player in a waiting rematch starts a fresh series under the
same rules, including a new deal without prior tribute or levels. Once
the hand has started, a replacement takes over the current cards and turn.
Reconnecting to a reserved seat preserves the series in either case.

From home, **Rules and scoring** also lets you set preferences for new
practice games, saved separately per title. Resuming a practice hand shows
its original rules. See [Big Two](../../Games/Card/BigTwo/README.md)
and [ChineseCards](../../Games/Card/ChineseCards/README.md) for details.

| Game | Seats | Main decision |
| --- | --- | --- |
| 大老二 · Big Two | 4 | Open with 3♦ and beat the lead |
| 斗地主 · Dou Dizhu | 3 | Bid or play against the landlord |
| 跑得快 · Run Fast | 3 | Beat the lead whenever possible |
| 掼蛋 · Guan Dan | 4 | Help your partner finish and advance |
| 十三水 · Chinese Poker | 2–4 | Set three private rows |
| 升级 · Tractor | 4 | Choose trump, bury eight and win tricks |
| 争上游 · Zheng Shangyou | 3–6 | Finish early to earn a higher rank |
| 五十K · Five Ten King | 4 | Capture point cards with a partner |
| 红十 · Red Tens | 4–5 | The red tens determine who plays together |
| 炸金花 · Golden Flower | 2–6 | Look, call, raise, compare or fold for points only |

Practice fills the rest of the table with computers. Each game keeps its
own practice hand with the original seat count. A clock marks a resumable
game in the chooser. The daily allowance is shared. There are no purchases,
transfers, prizes or cash value for game points. The earlier Big Two
store draft predates this catalogue. Review the full experience, including
Golden Flower, before preparing new store materials or rating answers.

## Playing a hand

Your seat is at the bottom. Play goes around the table toward your right.
Read the number on each opponent’s card backs for their remaining count.
One or two cards left turn the count coral. Passing leaves the count
visible. In nearby rooms the same seat numbers appear beside names at the
table and in the Golden Flower comparison menu. A gold highlight follows
the turn. Narrow panes and accessibility text sizes use a vertical list
with the same counts and statuses.

Played cards glide into the center from the seat that played them. A pass
leaves the previous play in place. The center shows public cards only,
including the most recent play in a Tractor trick. The opening play stays
beside the turn prompt so you can see what to follow while reviewing
the trick.

All ten titles use upright cards with the rank and suit at the top left.
Small hands show the full faces. Longer hands overlap in straight rows
that fit the available pane. Tap to select or deselect a card, or slide
across a row to select several. Starting on a raised card deselects the
range. Reverse direction before lifting your finger to shorten the range.
The highlighted cards and the combination update together while you slide.
Lift your finger before using the action buttons.

On your turn, swipe up on a selected card and release to play the group.
If the turn changes while your finger is down, lift it and start a new swipe.
With no selection, swipe up on one card to play it alone. Pull back before
release to cancel. You can also tap **Play**. The same rules apply either
way, including the choice of declaration for a Guan Dan wildcard play.
The cards follow your finger. Gold and a light tap mean the play is ready.
Release an invalid play to see why it failed and feel one warning on
supported devices. Your selection stays intact. Reduce Motion keeps
the highlights and instructions while disabling card travel, animated lifts,
turn fades and shaking.
When the hand area needs scrolling, vertical swipes scroll the table.
Select the cards and tap **Play** in that layout.

In Chinese Poker, select in placement order and confirm the layout.
In Tractor, confirm the eight cards to bury. Swiping never confirms either
action. Golden Flower keeps the hand hidden until you look and uses its
own actions.

## Sound and touch

**Settings** has independent **Sound Effects** and **Haptic Feedback**
switches for all ten games. Both start on. The sound switch keeps your
previous Big Two preference. The same controls are in Big Two’s sorting
menu. Sound effects respect Silent Mode and mix with other audio.

A short shuffle marks a new deal. Sliding across several cards gives
spaced taps. A confirmed play lands once, with a deeper sound for a bomb.
Passing has a quieter sound. A light tap marks your turn and a success
cue marks a win. Opponents’ moves never vibrate your phone. In Big Two,
Quick Undo cancels a move before its landing sound. Highlights, prompts
and scores work with both switches off.

The last public play lands before the scores appear. Reduce Motion
shows the result immediately. Neither setting delays the recorded move.

## iPad

In a full-size window the lobby seats players around the invitation. Tap the QR
code to enlarge it. In landscape the room controls move alongside the table.
Guests see the room code and their own seat after joining. Only the host can
share the invitation or start the game.

The hand normally stays below the table. Short landscape windows can place
long hands, Chinese Poker arrangements and Big Two beside the table to keep
the cards readable. If the hand and controls would overflow a short window,
the table and hand use separate compact panes. Crowded side seats put the
count below the name so the seat number stays visible. Large hands use
balanced rows and keep cards on their row as you play. Rotating the iPad
reflows the hand and keeps your selection. Narrow windows and accessibility
text sizes use the scrollable layout. Connection recovery and seat replacement
use the shared room controls. When the host changes games or rules, guests who need to
confirm see the changes above the seats.

## Big Two

[Big Two](../../Games/Card/BigTwo/README.md) deals thirteen cards to each seat.
The first play must include 3♦.

When the hand fits, Big Two also accepts a direct drop on the table.
Inside the drop target, the hand highlights just the card or selected group
that will be played. Hint suggests a legal play or pass.
Use Quick Undo within 2.5 seconds, or 5 with VoiceOver, to cancel a play
or pass. The game only sends it after that window. Back, leaving the
foreground or a room revision change cancels an unsent play. On a folded
display only the private pane shows the pending card faces.

Select one card and use the sorting menu or VoiceOver
actions to move it. The selection and order stay on this device. Each
guest sees only their own hand, public plays, scores and remaining counts.

Leaving solo practice saves the hand. To recover a hosted game after a
restart, select the previous hosted table on Home. Rejoin on the same
device. A released seat loses its reservation. A replacement takes over
the remaining hand and starts a fresh series for everyone's scores.
If discovery is unavailable after a restart, check Wi-Fi and Local Network
access and retry with the original seats intact. When transferring a seat,
compare the seat request number on both devices before approving. People
can share a nickname. The room's invitation code is the same for everyone.

## Test setup

Public links use `card-games://join/<UUID>`. In-app scans accept the
public scheme. For a parallel QA install set `VALIDATION_BUNDLE_SUFFIX`
and use that suffix on the registered system scheme too. Discovery uses
`_cards._tcp`. Never put another app's purchase IDs or recovery keys here.

Debug UI tests with `--isolated-practice` keep guest seat history under
the run ID in temporary storage. Use the same `CARDS_HOST_TEST` UUID
across launches of one test.

### Purchase regression tests

Run the `CardGamesPurchases` scheme with the `CardPurchases` plan. It runs
the purchase unit tests and only `CardPurchaseFlowTests` from the UI target.
The regular `CardGames` plan excludes this flow. The UI test checks that the
app receives an Xcode transaction before tapping purchase buttons. It uses
isolated preferences, the English UI and the local US StoreKit catalog.

For a reserved shared iOS simulator, use its UUID as `SIM`. Reuse the
`.QA` suffix for the app and its matching test bundles. From the repo root,
with the device lock held, run

```bash
xcodebuild -project Apps/CardGames/CardGames.xcodeproj \
  -scheme CardGamesPurchases -testPlan CardPurchases \
  -destination "platform=iOS Simulator,id=$SIM" \
  -parallel-testing-enabled NO -maximum-concurrent-test-simulator-destinations 1 \
  VALIDATION_BUNDLE_SUFFIX=.QA test
```

The local StoreKit catalog mirrors the 14-day trial and US $4.99 lifetime unlock.
A free player can start two practice hands a day. Joining, reconnecting
and resuming a hand do not require payment. Home shows **Full access** for
free players and **On trial** during a trial. The button disappears for
lifetime owners. **Settings** always shows purchase status and **Restore
Purchases**. If the device cannot save offline access, Settings shows a
warning even before a restore attempt. Reopening Settings while a restore
is in progress shows its result when it finishes. Opening Settings later
does not repeat a previous result.

Verify the real terms and pricing separately. Use the
[physical test sheet](../../QA/PhysicalAcceptance.md)
for the offline group run and [routing checks](../../QA/CloudRouting.md)
for Cloud evidence.
