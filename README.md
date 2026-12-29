# TCG Collection

A SwiftUI app for Mac and iPhone that tracks trading card collections, with a local card catalog and daily prices.
It covers four games: **Magic: The Gathering**, **Yu-Gi-Oh!**, **Riftbound** and **Cyberpunk TCG**.

There is no server and no account. Each device downloads the public catalog and prices itself, keeps them on disk, and
works offline afterwards. What you own lives in plain JSON files in a folder you choose (iCloud Drive by default), so
the Mac and the iPhone share it.

![The Collection on the Mac](docs/screenshots/mac-collection.jpg)

| A deck as a list | A deck as a gallery |
| --- | --- |
| ![A deck as a list](docs/screenshots/mac-deck.jpg) | ![A deck as a gallery](docs/screenshots/mac-deck-gallery.jpg) |

<p align="center">
  <img src="docs/screenshots/iphone-collection.jpg" width="250" alt="The Collection on the iPhone">
  &nbsp;
  <img src="docs/screenshots/iphone-deck.jpg" width="250" alt="A deck as a gallery on the iPhone">
  &nbsp;
  <img src="docs/screenshots/iphone-card.jpg" width="250" alt="A card's counts over a deck on the iPhone">
</p>

<p align="center">
  <img src="docs/screenshots/iphone-events.jpg" width="250" alt="Riftbound events on the iPhone">
  &nbsp;
  <img src="docs/screenshots/iphone-event.jpg" width="250" alt="An event with its rounds on the iPhone">
  &nbsp;
  <img src="docs/screenshots/iphone-profile.jpg" width="250" alt="The profile with its matchups on the iPhone">
</p>

The pictures show sample cards, decks and events.

## What it does

- **Collection.** One count per printing and finish, as a gallery or (on the Mac) a sortable table. Several cards can be
  selected and changed at once. A TCGplayer CSV export can be imported; the import shows every new, changed and missing
  row before it writes anything.
- **Quick Add.** Choose a set, type a card's number or name, press Return, and go on with the next card.
- **The card panel.** A click on a card shows its counts beside the list (on the iPhone in a sheet over it): owned, for
  sale, wanted, and in the open deck.
- **Undo.** Every change to a list or a deck can be undone and redone.
- **Wanted and For Sale.** A wanted list (with an optional pinned printing) and a for-sale list, a "Sold" action that
  keeps a record, a PDF of either list, and a picture of the cards you pick, with or without prices.
- **Decks.** Decks with each game's sections and formats (for example Commander, Extra Deck, Side Deck, Champion,
  Legends), a card search beside the deck, rule warnings, a deck text paste with suggestions for misspelt names, an export of a deck as text or as a picture, and a
  gallery or list view grouped by type. When two active decks need the same copies, you decide per card whether they share them or you buy more; the missing copies
  go to Wanted.
- **Events (Riftbound).** Paste a playriftbound.com event link and the form fills itself, or type the event. Each event keeps its rounds,
  your record and place, notes, and the deck as you played it.
- **Profile.** One per game: a name and a card as the picture; for Riftbound also your record, your matchups and the decks you played.
- **Sets.** Every set counted as a master set (each printing in each finish), with the cost to complete it.
- **Prices and history.** The day's TCGplayer market prices for every printing, and a 90-day price chart per printing
  from tcgcsv's daily archives (downloaded only after you say yes).
- **Roles.** Follow only the games you play, and turn the player role (decks) or the collector role (sets) on or off
  per game.
- **iPhone.** The same features in a tab bar, on the same folder.

The interface is English and always dark.

## Data sources

- [tcgcsv.com](https://tcgcsv.com): the catalog and prices of all four games (a mirror of TCGplayer), and its daily
  price archives. The app follows its usage rules: the data changes once a day, so a set is never fetched twice in one
  UTC day, an archive is never downloaded twice, nothing polls, and at most 4 requests run at a time.
- [playriftbound.com](https://playriftbound.com): the public page of an event, asked for only when you give its link. The
  registered players on it are never read.
- Card pictures: TCGplayer's product pictures, and [YGOPRODeck](https://ygoprodeck.com) for Yu-Gi-Oh! (clean renders
  instead of scans). Every picture is downloaded once and kept on the device.

This project is not affiliated with TCGplayer, tcgcsv, YGOPRODeck, playriftbound.com or the publishers of the games. Card names,
pictures and game names belong to their owners.

## Requirements

- macOS 27 and Xcode 27 (Swift 6). The iPhone build targets iOS 27.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): the `.xcodeproj` is generated from `project.yml`.
- No third-party Swift packages. The system `libarchive` reads the 7z price archives.

## Build and run

```sh
cp Config/Local.xcconfig.example Config/Local.xcconfig   # set your Apple team id (a free account works)
xcodegen generate
open TCGCollection.xcodeproj                              # run the TCGCollection scheme on "My Mac" or an iPhone
```

Or from the command line:

```sh
scripts/install-mac.sh             # Release build -> /Applications/TCG Collection.app
scripts/install-iphone.sh --dry-run  # the paired iPhone and the commands; without --dry-run it builds and installs
```

With a free Apple account an iPhone build runs for 7 days; install it again after that (the app keeps its data).

## Tests

```sh
# Unit tests (Swift Testing, macOS)
xcodebuild test -project TCGCollection.xcodeproj -scheme TCGCollection -destination 'platform=macOS' -derivedDataPath build

# Mac UI tests (XCUITest; they take the pointer while they run)
scripts/ui-test.sh

# iPhone UI tests in the iOS Simulator (iPhone 17)
scripts/ui-test-phone.sh
```

Tests never use the network or a real store: they run on saved samples of each source in
`TCGCollectionTests/Fixtures` and a temporary folder.

## Project layout

```
project.yml                 XcodeGen project
TCGCollection/              the app: App, Catalog, Prices, Pictures, User (the folder's files and their rules),
                            CSV, PDF, Games (each game's definition), Views, Look (the theme)
TCGCollectionTests/         unit tests and fixtures
TCGCollectionUITests/       Mac UI tests
TCGCollectionPhoneUITests/  iPhone UI tests
scripts/                    install, test and console scripts
docs/deck-rules-sources.md  the official source of every deck rule number the app checks
docs/screenshots/           the pictures in this README
```

## How it was built

The app was built in 8 days (November 11–18, 2026) by one developer directing [Claude Code](https://claude.com/claude-code)
agents, in seven phases: the catalog, the collection and its lists, decks, sets and roles, price history, the iPhone,
and the retirement of an earlier version. Version 2.0.0 (December 23–25, 2026) followed after a month of use: undo, the
card panel, Quick Add, the table, and a new look for every screen on both devices. Version 2.1.0 (December 28–29, 2026)
added events and the profile; 2.1.1 (December 29, 2026) sharpened the deck banners.

- **Design first.** A written design came before any code. Every open product question went back to the owner as an
  explicit decision, recorded with its reason.
- **One plan per phase.** Each phase had an implementation plan split into small tasks, with the exact behaviour,
  tests and constraints of each.
- **One agent per task, then a review.** A fresh agent built each task test-first; a separate reviewer checked it
  against the plan and for code quality, and findings went back for a fix round. At the end of each phase a
  whole-branch review and one fix wave closed it.
- **Checked on the real thing.** Every phase ended with the full UI test suite, an install, and a check by the owner
  on his own Mac and iPhone; the iPhone build was run on a real device with a step log read over the cable.

The result: 2,081 unit tests, 176 Mac UI tests and 119 iPhone UI tests, and no third-party dependency.

## License

MIT. See [LICENSE](LICENSE).
