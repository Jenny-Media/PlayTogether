# 同桌棋院 · Board Games

Track the first TestFlight build and launch in the [1.0 release checklist](../../QA/BoardGamesRelease.md).

Open [PlayTogether.xcworkspace](../../PlayTogether.xcworkspace) and select
`BoardGames`. The app uses iOS 17 or later and the local [Gomoku](../../Games/Board/Gomoku/README.md),
[Go](../../Games/Board/Go/README.md),
[Xiangqi](../../Games/Board/Xiangqi/README.md),
[Chinese Checkers](../../Games/Board/Star/README.md),
[Junqi](../../Games/Board/Junqi/README.md) and
[Chess](../../Games/Board/Chess/README.md) rules.
Run `xcodegen generate --spec Apps/BoardGames/project.yml` from the repository
root after changing targets or adding files. Keep Mahjong at its existing path.

| Scheme | Purpose |
| --- | --- |
| `BoardGames` | Regular app and `BoardGames` plan for app and UI tests |
| `BoardGamesVision` | Native visionOS app, local StoreKit catalog, shared app tests and spatial tests |
| `BoardGamesCI` | App tests plus all rules engines, BoardKit, room and purchase policy suites |
| `BoardGamesPurchases` | Debug only local StoreKit catalog and `BoardPurchases` plan |

Use a separate validation bundle suffix when running tests alongside existing
installs. Set the same suffix on both QA builds. Public QR codes use
`board-games://join/<UUID>`. In-app scanning accepts the public scheme, while
system routing in QA uses the scheme registered by that build. Bonjour uses
`_boards._tcp`. Each app owns its purchase products, license cache and saves.
Prices in the local fixture are for automated testing.

## Apple Vision Pro

Open the **BoardGamesVision** scheme with a visionOS 26 or newer destination.
The headset, iPhone and iPad can be in the same room. Each device renders its
own position. Only moves and existing room messages travel between players.

- **一盒一棋** opens with the Go case. Select any of the six games on the
  bottom strip to exchange the case. Choose **Computer Practice** directly
  on Home to configure a game against the computer. Opening the case or
  selecting the highlighted game again opens the same practice options.
  Resume and New Game stay below the scrolling options. When text is large,
  a separate sheet presents all five levels in front of the game selector.
  Gaze feedback follows the wood of the case and its hinged lid.
  Create and Join stay separate below the case. Same-device
  play remains available on iPhone and iPad. Reduce Motion skips the exchange animation.
- **Create Room** uses the selected game. **Join Room** opens the browser
  directly. Joining from setup puts matching games first. Invite friends by
  sharing a link or reading out the four-character code. On the headset, use
  nearby discovery, a link or code to join. Scanning a QR code stays on mobile.
- On Vision Pro, new players start in **Window Board** for practice, nearby
  play and watching. The board and its controls share one upright window
  alongside other apps. Resize it with the system window controls. Pick
  **Window Board** or **Free Board** below the games on Home or in
  **Settings → Default Board**. Both controls use the same saved choice.
  An existing choice survives an update.
- **Free Board** opens a movable horizontal board.
  Passthrough and Apple environments work in the same mixed space. Other
  apps’ windows return when you leave it. Pinch a walnut edge to move the
  board. The gold inlay lights up on both faces while you hold it. Use both
  hands to turn, tilt or resize it. A glass strip travels with the near edge
  and tilts up on a horizontal board. Its size follows the board within
  readable limits. Select **Info** to see players, difficulty and review
  controls on the same board. Spectators can step through moves and return
  to live play directly from the strip. The first time the board is ready,
  a short tip explains these gestures.
  Hover over either board choice to see how it affects other windows.
- Use the switch in the game controls to change boards while playing or
  watching. The position, turn, pending move and spectator replay cursor
  stay intact. Rematches keep this choice for the current practice session
  or nearby room. Switching leaves the saved default and other devices alone.
  Returning to Free Board at the same table restores your adjustments
  relative to your current seat and window, if still within reach.
  The board lifts from the window and returns to the same grid, using the
  current window position, orientation and size. Reduce Motion, missing
  tracking or an obstructed path near the wearer skip the animated flight.
  Practice rematches reuse the table. A new nearby round starts with
  fresh placement. Reset Position clears the adjustment. Placement stays
  on this device.
- **More → Lay Flat** and **Stand Upright** turn the board in place.
  Both preserve its scale. If the rim controls would pass behind the player,
  the board moves just far enough away to keep them in front. The same
  adjustment applies during resizing and when restoring a saved position.
  **Smart Alignment** gently straightens
  the board as you rotate it close to horizontal or vertical. Mint corners
  indicate alignment. Keep rotating to leave it or turn off Smart Alignment
  to keep an exact tilt. Both commands remain available with the assist off.
  These controls work for players and spectators in passthrough and Apple
  environments. The board floats freely and never attaches to a real surface.
- **Lock Board** disables the rim while keeping pieces playable. **Reset
  Position** brings it back within reach even when locked. If tracking is
  slow, the board waits for a level starting pose. A failed reset keeps the
  previous position. If the space cannot open, initial tracking fails or
  the wearer closes the space, a compact window offers **Resume Free Board**
  or **Resume Watching**, plus a choice to continue in a window.
  Reopening keeps the match and spectator replay cursor.
  Closing the space alone does not leave a nearby room. The game can advance
  while the window is open. Return to Home from practice or use the room
  controls for nearby play. Both orientation commands wait for placement.
  Each player and spectator can move their own board independently.
- The spatial board stays active at every text size. Free Board expands
  the attached controls for a required decision, setup, scoring, results or
  connection recovery. Window Board displays undo and draw requests below
  the grid so the intersections stay in place. The round back and review
  buttons keep their own hit areas. The compact controls limit text scaling
  to fit. Recent moves use the selected text size.
- Select a piece to see its legal destinations. Looking at a destination
  brightens its marker. Pinch to move or drag to the marked point. The headset
  keeps drag feedback on the board without the automatic touch magnifier.
- In 13×13 or 19×19 Go and Gomoku, the magnifying glass lets you select one
  of nine regions. Tap an enlarged intersection to return to the full board.
  The usual instant and confirmation modes still apply. During Go scoring
  the same control enlarges occupied points for marking and unmarking dead
  groups. It cannot place new stones during scoring.
- The host can change the game, swap first player and select a lineup between
  rounds. Friends can request a seat or watch. A spectator sees the public
  position and can rewind independently. Use the five timeline marks for
  jumps in a long game, the arrows for individual turns, and **Back to Live**
  to catch up. Army deployment remains private.
- **Save and Leave** pauses a hosted room. Resume it on Home to let friends
  reconnect. **End Room** removes its checkpoint.

The spatial target builds the same app sources and rule packages plus the
Vision directory. RealityKit receives only projected piece locations and
appearance. Ranks and move legality remain in the existing per-viewer logic.
The window owns the room and the move handler. The space displays its current
position or the spectator’s public replay. Moving the board cannot change the
logical grid or send a move. Device tracking provides a starting pose on entry
and reset. Alignment uses the orientation of the board in the immersive space.
It requires no room scan or Surroundings permission. The assist eases in
within 11° and holds level within 5°. Translation and resizing alone never
trigger alignment. Locking the board disables both orientation commands.

For validation, run the BoardGamesVision scheme on a reserved Vision Pro
simulator with a separate validation bundle suffix. Its UI tests use an
isolated host entitlement and disable advertising. The three-person tests
run genuine host, guest and viewer sessions on loopback. They exercise the
local transport without a public listener. Run the existing iPhone,
Duo and iPad tests separately, one destination at a time. On physical hardware
also check gaze precision at the board edges, direct and indirect gestures,
window resizing, returning from immersion, StoreKit, and mixed-device network
recovery in both hosting directions.

### Spatial assets

The six hinged display cases and reusable game models are authored in
[Blender](Artwork/Casework/README.md). Home keeps a level desk and displays
the selected case at an incline. The games share one freestanding board
rig with four walnut grips, gold inlay and a finished underside. The desk
is only on Home. SwiftUI draws the markings, move feedback and accessible
targets over the spatial board's logical grid.

Kaya.png and Walnut.png supply wood grain on all three devices. On iPhone
and iPad the overhead piece artwork comes from the same Blender models.
Symbols, ranks, move markers and hit areas remain live. The headset alone
loads the 3D case and piece models and the CaseIcons.png selector strip.

On a headset, check direct lift-off and indirect pinch gestures after a
quarter turn. Try selecting a pawn and pinching its head again to deselect it.
Check the adjacent landing after flipping Army Chess and rotating Chinese
Checkers. For a system Home check, press the Digital Crown mid-game and
resume in each display. Repeat as a spectator while reviewing an earlier
move. With another app visible, start directly in Window Board and verify
that the other app stays visible through turns, review and scoring.
Move, resize and stand the board upright. Check that the strip follows the
same edge and stays clear of the nearest row. Switch to Window Board, move
the window and switch back. Check the lift and return with Reduce Motion
both on and off. Open and close Info, then reset the board and repeat. Switch boards, start a
rematch and check that the board stays in the
chosen mode. Return Home and verify a new game uses the saved default.
During nearby play, keep looking at an intersection while your opponent
requests undo. Check that it stays in place as the request appears and
disappears. After two passes in Go, check that both players see which
side is reviewing the score.

## Play

On first launch, choose 简体中文, 繁體中文, English or Español. The globe on
the home screen changes this app's language independently of Card Games
and the device. Choose one of the six illustrated boards to see its
rules, available modes and setup options. Switching games in setup keeps
the mode. At a local result, rematch or choose a new game. Shared-screen
Junqi always uses 翻棋. The gear opens feedback, purchase, support and
privacy settings.

On iPhone, iPad and Vision Pro, an active table keeps the display awake
while playing or watching a live round, including the other player's turn.
A host managing a live round from the room screen stays awake even when
two guests are playing and the host has not opened Watch.
Normal auto-lock resumes when the last active table closes, pauses, loses
its connection, finishes or leaves the foreground.

Tap your nickname to edit it, refresh suggestions or page through family
titles. Only Save changes your name. New names can use up to 12 characters
and 240 UTF-8 bytes. Existing names up to 18 characters still work. Name
changes apply to new memberships. A returning seat keeps the name it had
when it joined. People sharing a name have distinct room numbers.

The home screen offers the latest dated practice and a list when there
are multiple saves or an older undated save. Five new computer practice
games are free per local day across all six titles. Resuming is free. Starting
over requires confirmation before replacing a save. Junqi variants and Go
sizes have separate slots. All player counts in Chinese Checkers share
one slot, so you can resume a four-player game while choosing a new
two-player game.

In Gomoku and Go, tap once or drag to an intersection and lift. In Xiangqi,
tap a piece and its destination, or drag it there. The current side faces the player in
shared-screen mode. Each nearby player sees their own side at the bottom.
The nine Xiangqi files count from each player's right. Red uses Chinese
numerals and Black uses Arabic digits. Flipping swaps the two edges and
keeps the numbers upright. Recent moves and replay use the mover's files,
so a spectator sees the same move even when looking from the other side.
For example, 炮二平五 and 马8进7 appear as C2.5 and H8+7 in English and Spanish.
The family rules simplify perpetual check and chase. Flip the board
without changing seats. Replay shows the stone sequence as it was when opened.
The live game continues and closing replay returns to its current state.

**Instant** is the default. Tap or drag to play without a countdown. Set
**Confirm Move** in Settings or at the table to preview on this
device in all six games. Choose another destination, cancel, or confirm
immediately. Only the confirmation button submits a preview. Changing
modes, flipping the board, leaving the foreground or changing the active
position clears it. A waiting member coming or going preserves it. The board has its own space so status, messages and controls
cannot shift the grid.

**Board magnifier** defaults to **Automatic** on iPhone and iPad. Hold or
drag with a finger for about 120 ms to see a 2× view when neighboring
positions are less than 40 points apart. Resizing the board or changing
the game can change the spacing. Choose **Always** or **Off** in Settings
or Move controls to override the size rule. A saved On or Off choice
carries over as Always or Off. Pencil, mouse and trackpad input never
trigger the lens. Mac and Vision Pro omit this setting. Manual region
zoom on Vision Pro is independent.

Junqi uses the tile's own animation without a magnifier. In Instant mode,
hold a covered piece for 350 ms and release on the same piece to reveal it.
Sliding away cancels the reveal. In Confirm Move, select a tile and tap Reveal.

Move sounds are on by default. The switch in Settings affects only this device. Previewing, undoing or replaying a move
is silent. The app respects Silent mode.

In computer practice, leaving preserves the match. Undo returns to the previous
human decision. In shared or nearby Gomoku, Go, Chess and Xiangqi the player who moved last can
request a takeback. The opponent may agree, decline or play on. Both devices
need a build with undo support. A new host or guest hides the control when
the other device lacks support. Gomoku uses freestyle rules with no clock.
Xiangqi players may also offer a draw. A replacement cancels pending offers.
Reconnecting to your own seat preserves them. Practice saves are independent
and share the app's daily allowance.

## Nearby rooms

Choose **Create Room** on Home to host immediately. The first room uses
Gomoku. Later rooms default to the last game you hosted. Invite friends
with the code, QR or share link. **Change Game** lets you change games,
board sizes, variants or player counts in the waiting room. Tap **Done**
to share the rules without starting or disconnecting anyone. Only the
host needs an active trial or lifetime unlock to open a new room.

Choose **Join Room** on Home to browse nearby rooms, scan a QR code or
enter an invitation code. Check the host, game and whether new members
will have to wait. Joining is free.

With exactly enough available players, tap **Start Game** directly. For a
duel, the host can swap who starts. The room never starts automatically.
Check teams for four-player Junqi. Choose players when there are extra
people or computer seats. Resting members are excluded. A disconnected
seat stays reserved until explicitly released.

The host edits the next lineup privately. Everyone else keeps the current
result until a new round starts.

- **再来一局** keeps the same people, rules and computers, with the usual
  rotation of sides or starting turn.
- **更换棋手** lets you pick different players for the same game. A request takes
  priority in suggestions, followed by waiting time and room order.
- **更换游戏** lets you change the rules, size, number of players or game. Check
  the selected and waiting names before starting. A change in availability
  during editing requires another review. Browsing a different game and
  coming back preserves the seat order and any places left vacant.

Guests can ask to play, withdraw a request, rest until they return or
suggest a game. Up to six people can stay connected. Offline reservations
count toward that limit. Chinese Checkers computers use separate places
and require at least two human players. Hosts can sit out and still manage
the room, except in Junqi, where the host plays and all seats are human.
Waiting members can watch the public board, step through recent moves, return
to live play and request a seat. When a round ends, an open spectator
view stays on the final move until the viewer returns to the room or a
new round starts. Only Gomoku offers a replay to members arriving after
the result. Older hosts may return the viewer to the room at the end.
Players alone receive their playable positions. Junqi withholds the board
during deployment and masks private ranks in live play and replay.

On iPhone Duo in Book, the board occupies the left pane. In Tabletop the
board defaults to the lower pane for players and the upper pane for viewers.
Use Board Position to choose either pane or return to Automatic. Separate
preferences for playing and watching persist on this device. Rotating or
changing the pane keeps an unconfirmed move when the turn is unchanged.
From any game, Play Nearby offers Create Room and Join Room. The browser
lists the chosen game first and keeps other rooms available.

An active player's disconnection pauses play. A waiting player's absence
does not. Rejoin on the original device. The invitation checks again while
the previous connection closes. Use **Search Again** if the seat still looks busy.
Returning to a reserved seat uses the room nickname shown in the preview.
After the host releases a reservation, join with your current nickname.

While disconnected, **Return Home** only exits on this device. The host
may still hold your seat and wait for you. Reconnect before choosing
**Leave Room** to give up your seat. Once the host receives an active
player’s departure, the room shows their place as locked until the host
chooses **Room → End Round**. A new or returning guest can wait in another
open place if one is available. Ending the round keeps everyone else in
the room and clears the locked place without scoring. In the lobby
or after a result, the host may explicitly release an offline reservation.
Wait for offline members to reconnect before changing rules, or release
their seats. To close the room for everyone, confirm **结束房间**.

Home shows one saved host room. Tap its card to return, continue, recover
or see the result. **Room Options** on the card also lets a host discard
the save without buying access or creating another room. **Create Room**
first shows the saved game and
room code. Resume it, cancel to keep both the save and your new setup, or
confirm **End Room and Create New**. Resuming a game in progress or
viewing a result stays free after a trial expires. Creating a new room
or resuming a lobby requires hosting access. The old save remains usable
if writing the replacement fails. A successful replacement ends recovery
for everyone in the old room. **Join Room** is only for guests. Check Wi-Fi and Local Network permission before retrying
a failed connection. New rooms use distinct
advertised game IDs. Earlier rooms and their checkpoints retain their
original rules, including the previous replacement approval flow. Finish
those rooms before creating a new one.

## Practice difficulty

Run the [offline strength benchmark](../../QA/BoardGames/Benchmark/README.md) to compare adjacent levels with paired openings and replay checks.

All six games offer Easy, Medium, Hard, Expert and Ultimate using local Swift code.
The [strength ladder](../../QA/BoardGames/Benchmark/StrengthLadder.md) compares all five levels with local reference engines on a Mac. The app never runs those engines. Go uses the same [bundled g170 weights](../../Games/Board/Go/Weights.md) for a single policy evaluation on Medium through Expert and a tree search on Ultimate.

Xiangqi uses the [Pikafish team’s CC0 Xiangqi network for Fairy-Stockfish](../../Games/Board/Xiangqi/Weights.md) with our Swift search from Medium through Ultimate. Easy retains its beginner rules. See the [current paired results](../../QA/BoardGames/Benchmark/XiangqiReview.md).

When iOS reports serious or critical heat, the device running the computer opponent shows a thermometer during active play at levels that can use a reduced search budget.

- Ultimate in every game.
- Hard and Expert in Xiangqi. Medium shows the notice only when the neural weights are available.
- Hard and Expert in Chess, Open Junqi after deployment and Gomoku from the fifth stone.
- Expert in both Junqi team modes with 84 or fewer pieces, and in Hidden with 38 or fewer pieces. Before that threshold in Hidden, the notice can appear on the computer's turn if a recent quiet route is still reachable on the public board. The check allows an engineer's range without reading hidden ranks.

Search and time budgets drop to one quarter or one eighth. The selected difficulty stays the same and the notice clears after cooling. Low Power Mode alone reduces the budget by half without showing a heat warning.
In nearby Chinese Checkers with computer seats, the host also sees the warning in the room and while watching live, even when the human players are all guests.
See [Ultimate measurements](../../QA/BoardGames/Benchmark/Ultimate.md), the [Go update](../../QA/BoardGames/Benchmark/GoUltimate.md) and the [Junqi Flip and Gomoku update](../../QA/BoardGames/Benchmark/Defense.md) for results and limitations.
Practice works offline. Each game remembers its own selection locally, starting at Medium.
Select a level in game setup or in the move menu during a game. The
host also controls the level of any computer seats in Chinese Checkers.
A change applies to the next computer decision and keeps the saved game.

| Game | Easy | Medium | Hard | Expert | Ultimate |
| --- | --- | --- | --- | --- | --- |
| Gomoku | Spread out as Black and block straight fours | Defend more actively and block broken lines and forks | Search forcing fours and compare replies | Search deeper and screen for forcing counterattacks | Search forcing lines and extend White’s defense against forks |
| Xiangqi | Check whether the mover is exposed | Neural search up to 1,900 nodes | Neural search up to 4,500 nodes | Neural search up to 18,000 nodes | Neural search up to 200,000 nodes with a 2.8-second search deadline |
| Chinese Checkers | Limit opening jumps and allow longer routes later | Plan multi-jump routes | Advance trailing pieces and fill deep camp holes | Set up the next jump and anticipate other moves in six-player races | Plan several turns and anticipate rivals’ routes |
| Junqi | Prefer nearby captures | Evaluate visible battles and safer flips | Defend flags and assess recaptures and possible mines | Project follow-up attacks and evaluate covered battles from visible information | Read visible exchanges and weigh possible reveals using public history |
| Chess | Check threats one ply ahead and take more risks with a material lead | Three plies with a queen safety check | Extend captures and checks with 1,100 nodes | Deepen tactical search to 5,500 nodes | Search up to 48,000 nodes |
| Go | Prefer captures, avoid self-atari and give White more space on smaller boards | Save threatened chains and take clear network recommendations | Use more network suggestions and check recaptures | Consult the policy at a lower threshold and reinforce groups earlier | Read ladders and use a ten-block network to guide search and finish captures |

## Go

Choose 9×9, 13×13 or 19×19. Each size has its own practice save. All sizes
share one difficulty preference and the same daily allowance as other games.
To finish, pass on consecutive turns. Mark dead groups, check the area score
and accept on both sides. Any change cancels the previous approval. Resume
play if the players disagree. Easy through Expert always pass after you
pass. Ultimate may finish a capture first if passing would lose on the
unmarked board. You can play or pass again. All levels accept your markings.

## Chess

Select a practice level on the home screen. Each move starts by choosing
a piece. Tap the destination once or drag directly there. On the last rank,
choose a queen, rook, bishop or knight before the move is sent. Games are
untimed. A third occurrence or the fifty-move rule draws automatically.

Try a nearby game with 1. a4 c5 2. Ra3 c4 3. Ra1 a6 4. b4. Lock and
unlock Black's phone before capturing en passant with cxb3. Finish with
5. f3 e5 6. g4 Qh4#. Compare both replays, then swap colors on rematch.

## Group games

Choose 2, 3, 4 or 6 seats for Chinese Checkers. Computer practice fills all
other seats. On a shared screen everyone takes a turn. For a nearby match
choose how many computer players to add, leaving at least two human places.
Each player sees their own camp at the bottom. A symbol on each marble and
a numbered goal distinguish the camps. Tap a marble, then tap a highlighted
destination or drag to it. The game finds a shortest legal route, including
multiple jumps. Replay advances by one complete turn at a time.

In Chinese Checkers, shared-screen players can undo the last move once.
In practice, undo takes back your move and the computer replies. Nearby
players can cancel a preview in **Confirm Move** but cannot take back a
submitted move. Draws are automatic. See the [rules](../../Games/Board/Star/README.md#end-of-play)
for the turn limit and blocked positions.

Try four devices in one room. Let two guests wait through a Gomoku game,
then start four-player Chinese Checkers. Check that each player sees their
own camp and the same turn. Disconnect a guest partway through choosing
a jump. The board must be unchanged when they return. Have them play
the complete route once and compare all four move counts. Repeat with
two people and two computers, then try a rotated opening on rematch.

## Junqi

Choose a variant before starting. 翻棋 lets two people share a screen.
For a private setup use one device per player or play against computers.
Each variant keeps an independent practice save. Swap two pieces in
your formation or shuffle it, then confirm. Only the completed formation
goes to the host. In 明棋 everyone sees the ranks after the last player
confirms. In 暗棋 the opponent's ranks stay hidden. The host resolves
battles. In Instant mode, hold a covered piece for 350 ms and release
on the same piece. Lifting early or sliding off cancels. VoiceOver can
activate a covered piece without holding. In Confirm Move mode, select a
covered piece and tap Reveal. A hold cannot bypass confirmation. The
preview never shows a rank or battle result. Tap or drag to move normally.

For a team test, invite four players and a fifth waiting member. Compare
opposite partners in 四暗 and 双明 before and after all four confirm.
Only 双明 shares a partner's ranks after setup. Repeat after locking and
rejoining. Compare the battle result and each player's replay. The
waiting member should see no board until setup completes and no private ranks in live play or replay. The first flag capture
ends the team game under the current family rules.

## Two-phone acceptance run

Record the source revision, version and build, both models and OS versions,
languages, network state and purchase fixtures in the [milestone log](../../QA/PlayTogetherMilestone.md).
Use the test catalog on the host to start a trial before disconnecting from
the internet. Use a free guest. For the offline run keep Wi-Fi enabled on both
devices with cellular data off and no shared access point.

1. Host a room. On the other phone check the rules before joining by QR. Start
   another game with a four-character code. Verify the other app's rooms and
   invitation links cannot be used.
2. Choose Confirm Move, tap H8, wait five seconds and cancel. Check that
   White never sees a stone or gets a turn. Switch back to Instant.
   Play black at H8, white at H9 and black at I8. Lock and unlock the guest.
   Check the same three stones, seat, turn and names on both devices. Try an
   undo request, first declining and then accepting it.
3. Interrupt the host before and after a confirmed placement. Relaunch and
   choose to resume. Rejoin with the guest's original phone. Inspect both
   positions and verify the interrupted move appears at most once. Check
   missing-host feedback and retry.
4. Finish a line of five, compare the result, replay the final move and
   rematch. Check black changes sides. Verify a missing invitation preserves
   the active board. End the game and confirm the save has been removed.
5. Repeat with the local network permission denied, then restored. Check
   VoiceOver, Reduce Motion and independent languages. Recheck a saved
   Mahjong hand and invitation using the same shared package revision.
6. At a Gomoku result, switch to Xiangqi. Keep the same invitation. Send a
   takeback, interrupt the guest, reopen and accept. Play to a result. Compare
   move order and position, then rematch and verify the guest starts as red.

Keep physical results separate from simulator, loopback and TestFlight records.
