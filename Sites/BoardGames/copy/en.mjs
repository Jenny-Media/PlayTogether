export default {
  lang: 'en', language: 'English', directory: 'en',
  name: 'Board Games · Play Together', short: 'Board Games', apps: 'More Jenny Media apps',
  nav: ['Home', 'Rules', 'Support', 'Privacy'], skip: 'Skip to content',
  tagline: ['One table.', 'Six games.'],
  intro: 'Pass one device around or turn on Wi-Fi to play on separate devices. You don’t have to join a network. Up to six friends can stay in the room as you switch games and swap players. Practice solo at five levels in every game.',
  home: {
    kicker: 'Play with friends nearby', lead: ['Share a screen or bring your own.', 'Keep Wi-Fi on. No internet needed.'],
    phone: 'Red’s Xiangqi board on iPhone', tablet: 'The same position from Black’s side on iPad', sides: 'Red on iPhone　·　Black on iPad',
    get: 'Get the app', available: 'Look for Board Games on the App Store when it launches.', watch: 'Watch demo', close: 'Close',
    chapters: 'Choose a scene', transcript: 'Read the transcript', nearTitle: 'Start a game in three steps.',
    steps: [
      ['Create a room', 'Turn on Wi-Fi on each device. One player with full access hosts. You don’t need to join a network.'],
      ['Invite friends', 'Choose a nearby room or scan the host’s QR code on iPhone or iPad.'],
      ['Start playing', 'The host picks a game and players. After a round, switch games in the same room.']
    ],
    choose: 'Pick a game', how: 'How to play %',
    games: {
      xiangqi: ['Xiangqi', 'Face off across the river.', 'Read your friend’s opening moves. Play on separate devices or take turns on one.'],
      go: ['Go', 'Every stone shapes the board.', 'Learn on a 9×9 board, then invite a friend to a full 19×19 game.'],
      gomoku: ['Gomoku', 'Just one more stone.', 'Look along a row, a column or a diagonal. Who will spot the line of five first?'],
      checkers: ['Chinese Checkers', 'Find a shortcut home.', 'Play with up to six people. Chain your jumps across the star using any player’s pieces.'],
      chess: ['Chess', 'Put the king in check.', 'Try an opening against the computer and play it through to the endgame.'],
      junqi: ['Junqi', 'Protect your flag.', 'Watch where your opponent moves and keep your plans hidden. Play head-to-head or in teams of two.']
    },
    spaceTitle: 'Bring the board closer.', space: 'Start in a window, then switch to Free Board. Pinch the edge to move it. Use both hands to rotate or resize it.',
    practice: 'Practice against the computer', solo: 'Play a round on your own.', allowance: 'All six games have five levels. Start five free computer games each day across the collection. Resuming a game doesn’t count.',
    start: 'Ways to play', free: 'Join a room for free', join: 'Join friends and reconnect for free. On iPhone and iPad you can also share a screen and take turns.',
    price: 'Lifetime access for US$4.99', unlock: 'Host rooms and practice without limits. Eligible players can try it free for 14 days. No automatic renewal. Go online to start the trial, purchase or restore access. Local App Store prices apply.',
    nearby: {
      title: 'Nearby play', watch: 'Watch nearby play', note: 'We recorded the same moves in separate local test rooms on iPhone and iPad simulators, then synced the views and move sounds.',
      shots: [
        ['Move', 'Red advances a soldier on iPhone. Black replies with a horse on iPad.', 'One move. Two screens. [Two clicks]'],
        ['Room', 'Home shows Create Room and Join Room. A friend joins the host in the room.', 'Create a room. Friends tap Join.'],
        ['Wi-Fi', 'Red moves a cannon and Black advances a soldier. Both boards update.', 'Wi-Fi on. Play offline. [Two clicks]'],
        ['Switch', 'The same players switch to Chinese Checkers and each makes a jump.', 'Change games. Keep the room. [Two clicks]'],
        ['Games', 'Xiangqi, Go, Gomoku, Chinese Checkers, Chess and Junqi.', 'One table. Six games.']
      ]
    },
    vision: {
      title: 'Play on Apple Vision Pro', watch: 'Watch spatial play', note: 'Recorded in the visionOS simulator. The board and both transitions are from the app. Pauses are shortened and move sounds are synced in the edit.',
      shots: [
        ['Window', 'A Xiangqi practice game starts in a window with Red closest to you.', 'Start in a window.'],
        ['Free Board', 'The board tilts toward you. The game controls sit just below its edge.', 'Switch to Free Board.'],
        ['Select', 'The center red soldier is selected. Its destination lights up.', 'Select a soldier.'],
        ['Reply', 'Red advances to the river and the computer replies as Black.', 'The computer replies. [Two clicks]'],
        ['Return', 'The window shows the same board after both moves.', 'Back to the window. Same game.']
      ]
    }
  },
  games: 'Choose a game', guide: 'Read the rules', help: 'Join a game', players: 'players',
  accessTitle: 'Who needs full access?',
  access: [
    ['Everyone can join', 'Join a nearby game or return to your seat for free. Sharing one screen is also free on iPhone and iPad. Start five free computer games each day across all six titles. Resuming a saved game doesn’t count toward the daily limit.'],
    ['The host can try it free', 'Full access lets you host nearby games and practice without limits. Eligible players can try it for 14 days. The trial ends automatically and you won’t be charged.'],
    ['Keep it for $4.99', 'A one-time purchase unlocks this app permanently. The US price is $4.99. Check the App Store for your local price. Go online to start the trial, buy or restore.']
  ],
  ruleTitle: 'How to play',
  ruleIntro: 'Tap to choose a piece, then tap its destination. You can also drag it there. In Gomoku and Go, tap an empty intersection or drag and lift. On iPhone and iPad, hold or drag with a finger for a 2× view. Automatic shows it when points are close together. Choose Automatic, Always or Off under Board magnifier in Settings or Move controls. Junqi has no magnifier. Each game remembers its own practice level. Choose Easy, Medium, Hard, Expert or Ultimate before or during play.',
  boards: [
    ['Gomoku', 'Find five in a row', 'Black fills the gap to make five.',
      'Black goes first on a 15 × 15 board. Place one stone at a time on an empty intersection. Once placed, a stone stays put.',
      'Connect five or more in a row across, down or diagonally to win. If the board fills without a line, the game is a draw. Swap colors for the rematch.'],
    ['Go',
      'Surround more territory',
      'Play at the marked point to take the white stone’s last liberty.',
      'Choose 9×9, 13×13 or 19×19. Black starts. Stones connected horizontally or vertically share liberties, the empty points next to them. Remove an opposing group when its last liberty is filled. A move must leave your group a liberty after captures and cannot repeat a previous board position.',
      'Pass twice in a row to score. Tap a group to mark it dead or tap again to restore it. Each live stone and each empty point surrounded by just one color scores one point. White gets 7.5 extra points. Both players accept the same score or resume play to settle a dispute. In practice, Easy through Expert pass when you pass. If Ultimate is behind on the board, it may play on to finish a clear capture. You can play or pass again. All levels accept the groups you mark dead.'],
    ['Xiangqi', 'Guard your general', 'The red cannon jumps over one piece to take the black chariot.',
      'Red moves first. The general moves one step straight and advisors one step diagonally inside the palace. Never leave the generals facing each other on an open file. Whoever has no legal move loses.',
      'Chariots slide straight. Cannons do the same, but need exactly one intervening piece to capture. Horses move in an L if their first straight step is clear. Elephants move two points diagonally with a clear midpoint and stay on their own bank.',
      'Soldiers advance one step and can move sideways after crossing the river. On the third occurrence of a position, a lone perpetual checker loses. Otherwise a lone perpetual chaser loses. Other repetitions draw under these family rules.'],
    ['Chinese Checkers', 'Race to the opposite camp', 'Jump twice, changing direction after the first landing.',
      'Choose 2, 3, 4 or 6 players. Fill the ten holes in the opposite camp with your own marbles before anyone else. You can pass through any camp.',
      'Take one step to a neighboring empty hole or jump over an adjacent marble of any color into the empty hole just beyond. Jumped marbles stay put. Chain jumps in any direction without revisiting a landing or your starting hole. Choose the final hole and the game finds a shortest route.'],
    ['Junqi', 'Capture the flag', 'An engineer turns at a railway junction to clear a mine.',
      'In Flip, share one screen. Hold a covered piece briefly and release to reveal it. Lift early or slide off to cancel. With Confirm Move on, tap the piece and then Reveal. You can also move one of your own revealed pieces. Choose separate devices for private deployment. For four players, sit opposite your partner. The first flag capture wins for the whole side.',
      'In a duel, Hidden keeps opposing ranks private and Open reveals both armies after setup. In four-player games, Shared ranks lets partners see each other’s ranks once everyone confirms. In Hidden ranks even your partner’s pieces stay concealed.',
      'Place the flag in a rear headquarters, mines in the back two rows and bombs behind the front row. Move one road link or travel along a clear straight rail. Engineers can turn on rails. Occupied camps are safe and pieces in headquarters stay there.',
      'Higher ranks beat lower ranks. Equal ranks remove each other. An engineer clears a mine. A bomb removes both combatants, except when it captures a flag. Losing your commander reveals your flag in deployment games.'],
    ['Chess', 'Checkmate the king', 'The knight jumps two squares up and one across.',
      'White moves first. Never leave your king under attack. A king moves one square. Rooks slide straight, bishops diagonally and queens either way. A knight jumps in an L. Checkmate wins. With no legal move and no check, the game is drawn.',
      'Pawns advance one empty square or two on their first move if clear. They capture diagonally forward. Immediately after an opposing pawn advances two squares past yours, you may capture it on the square it crossed. Promote to a queen, rook, bishop or knight on the last rank.',
      'To castle, move the king two squares toward an unmoved rook. The king must also be unmoved, the path empty, and the king’s start, crossing and destination squares safe. Threefold repetition and the fifty-move rule draw automatically.']
  ],
  supportTitle: 'Help at the table',
  wifi: ['Keep Wi-Fi turned on throughout the game.', 'Whether you’re connected to a Wi-Fi network or not, you can play together.'],
  supportIntro: 'Allow Local Network access for Board Games on each device. Only the host needs full access.',
  joinTitle: 'Start a nearby game',
  join: [
    ['Host', 'On Apple Vision Pro, choose a game on Home, then select Create Room. Go is selected by default. On iPhone and iPad, Create Room uses the last game you hosted, or Gomoku the first time. Share the code, QR code or link. Use Change Game to adjust the rules.'],
    ['Join', 'On Home, choose Join Room and select a nearby room or enter its four-character code. You can also open an invitation link. On iPhone and iPad, you can scan a QR code or select a game and choose Play Nearby → Join Room. Only scanning needs camera access.'],
    ['Play', 'When two people are ready for a two-player game, the host taps Start Game. Swap who goes first if needed. With extra players, tap Choose Players to pick who plays. Review teams for four-player Junqi.']
  ],
  questions: [
    ['How do we switch games or players?', 'After a game the host can choose Play Again, Change Players or Change Game. Choose as many players as the next game needs. Everyone else can wait in the room, request the next round, take a break or suggest a game. A third friend can join a game in progress and tap Watch Game to rewind and return to live play. Private Junqi ranks stay hidden.'],
    ['Why can’t I see the room?', 'Keep the devices close together with Wi-Fi on and use the same app version. In the device’s Settings → Privacy & Security → Local Network, allow Board Games. Return to Join Room.'],
    ['What if someone disconnects?', 'Keep their seat. If the host app restarted, the host taps the saved room on Home. Guests rejoin on their original devices. To give up a seat, reconnect before leaving.'],
    ['Why does a room with five people look full?', 'A disconnected player’s seat stays reserved. If an active player leaves a full room, their place can stay unavailable until the host chooses End round. This ends the game without a score and keeps the room open.'],
    ['How do I start a different room?', 'Each host device saves one room. Tap Create Room to return, cancel or confirm End Room and Create New. Replacing it prevents everyone from resuming the old room. To stay together, return to the room and choose Change Game. End any unfinished round first. To clear a save for free, open Room Options on its Home card, choose Discard saved game and confirm.'],
    ['How do I resume practice?', 'On the original device, tap the latest game on the home screen or look under All saves when available. You can also choose the same game and settings, then Play vs. Computer → Resume Game. Only new games count toward the daily limit.'],
    ['Can I check a move before playing it?', 'Moves play immediately by default. Turn on Confirm Move in Settings or during play to preview a move, change the destination or cancel. In Gomoku, Go, Xiangqi and Chess you can also request a takeback from your opponent.'],
    ['How do I change my name or language?', 'Tap your nickname on the home screen before joining. Tap the globe to choose Simplified Chinese, Traditional Chinese, English or Spanish. Each player can choose independently of the device language.'],
    ['How do I restore a purchase?', 'Go online with the Apple Account used for the purchase. Open the gear on the home screen, then Full access → Restore Purchases. Restoring keeps the original trial end date. Purchases in other apps are separate.']
  ],
  contactTitle: 'Ask Jenny Media',
  contact: 'Include the app version and build, device models, OS versions, language and steps to reproduce the issue. Leave out names, invites, hidden ranks, payment and account details.',
  privacyTitle: 'Privacy policy',
  privacyIntro: 'Jenny Media LLC makes Board Games · Play Together. You can play without creating an account with us. We do not operate a game server, track you for advertising or sell your data.',
  updated: 'Updated December 21, 2026',
  privacy: [
    ['On your device', 'The app saves your language, sound and move preferences, nickname, practice games and daily allowance on your device. Change your nickname before joining or hosting. Local game saves let you pick up where you left off.'],
    ['Nearby players', 'Your device advertises the room ID, host nickname, game settings, availability, protocol version and public key on the local network. When you join for the first time, the host receives your current nickname and a seat token. When you return to a reserved seat, the app sends the nickname shown in the room preview and the seat token. Older rooms may still receive your current nickname. Use a nickname you’re comfortable sharing.'],
    ['What others see', 'Members can see names, seat status, requests, suggestions and results. Players receive the board allowed by the rules. On compatible versions, waiting members receive the public board and moves for live viewing and replay. They cannot see hidden Junqi ranks or watch deployment. After Gomoku ends, everyone in the room, including people who join before the next round, can replay the moves. Hidden Junqi ranks are not part of this replay.'],
    ['Returning to a game', 'The host keeps a recovery copy in the device keychain, including seats, moves and private Junqi positions. A guest device keeps up to 24 recent seat records including room ID, host key and a random token. Releasing a seat cancels its reservation. In older rooms that allow replacements, a replacement sees the ranks available to that seat. The host can discard the save. This does not erase information already seen by others.'],
    ['Invitations and permissions', 'The app uses Local Network to find and join games. With your permission the camera scans invitation QR codes on your device. The app does not save or send camera images. Use the four-character code instead, or change permissions in Settings. When you share a link, the service you choose receives the room invitation.'],
    ['Purchases', 'Apple processes payments. The app checks purchases with StoreKit and caches access status, trial dates and a trial transaction identifier in the device keychain. This lets the app recognize an existing trial or unlock. We do not receive your card details. Keychain records may survive app removal.'],
    ['Website and support', 'This website uses no analytics scripts or tracking cookies. Our web host, Vercel, processes connection information such as your IP address to deliver and protect these pages. If you email us, we receive your address, message and any attachments. We use them to respond and resolve the issue, and keep them only as long as needed for support or legal obligations.'],
    ['Your choices', 'You can stop nearby play or revoke Local Network and Camera permissions. Contact us below about privacy, access, correction or deletion of support correspondence. Jenny Media cannot remotely erase a game saved on another player’s device.']
  ]
}
