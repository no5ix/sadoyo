# 0019. An X Clipboard page belongs to the scope that asked for it, and its card menu is a rule

- Status: accepted
- Date: 2026-12-07
- Context: The X Clipboard History panel pages by 32 cards and grows that list
  with a `Load more` button, and it filters by three scope chips (Pinned, Text,
  Images). The two interacted badly: a page asked for under one scope was
  appended to the cards of the scope the user had already chosen, so opening the
  Images list kept the text cards of the whole history on screen under a footer
  that counted only images, and opening Text kept images. The store's filter was
  never the fault: `matchesFilter` is a plain test on the record's kind, and the
  index of the day the report was made on holds 34 text and 33 image records, no
  record carrying both payloads. Cards of both kinds under one chip cannot come
  from that predicate. They come from the list on screen being built out of two
  answers at once: the cards of the old scope, and the count of the new one.
  The panel also grew a card menu with no rule behind it: rows were written where
  they were drawn, so a row's conditions, its label, and its action lived in
  three places, and the menu the original panel had (path of an image's file, a
  pin promoted to the head of the pinned list, a range paste over the cards the
  user is looking at, a selection pasted in the order it was clicked) had no
  single place a port could be checked against.
- Decision: A page is tagged with the scope that asked for it, and the menu is a
  function of the card.
  - **A page belongs to its `(filter, query)` scope.** The model keeps the scope
    of the list it is rendering. `Load more` is refused under a scope whose list
    has not answered, and a page is merged only into a list of its own scope;
    anything else replaces the list. The footer's count and the cards on screen
    therefore come from one answer, always.
  - **The scope decides the order, not only the members.** The Pinned scope
    orders a promoted pin first, then the newest promotion, then the rest in the
    history's chronology. Every other scope stays in time order, where a pin is
    one card at its own timestamp. Paging a list whose order the panel does not
    know would page a list the user is not reading.
  - **A card's menu is data.** `XClipboardSupport.cardMenuItems(isPinned:isImage:
    isSelected:hasSelection:hasSelectedImage:isTopMarked:)` returns the rows, in
    order, with the separators only where two groups both have rows. The card
    draws what that returns, calls `menuLabel` for the word, and `perform` for
    the action. A row that draws and does nothing cannot exist, and every row is
    asserted to have a label in all fifteen languages.
  - **A path action is the file, never the picture.** Paste Path and Copy Path
    put the stored PNG's absolute path on the pasteboard as text, and the
    path-mode range and selection rows replace an image card with that path while
    a text card keeps its text. The store answers a path only for a file it can
    see (`imagePath` checks `fileExists`), so a card whose file retention deleted
    is refused with a notice, and a terminal never receives a path that opens
    nothing. The picture is never decoded to report where it lives.
  - **`Top` is a marker on the pin, and it reorders the pinned list only.** A
    promotion sets `isTopMarked` and a `topMarkedAt` stamped after every
    promotion before it, on the pinned copy. It never rewrites the record's own
    timestamp, so `Remove from Top` puts the card back exactly where the
    chronology had it, and unpinning drops the marker with the pin. A day index,
    which never carries the marker, is not rewritten by a promotion.
  - **A range is the visible list, named by card, not by position.** "Paste from
    Current to First" types the clicked card, then every card above it in the
    list the panel is showing, in that order. A card that is no longer in that
    list is pasted alone. A row index into the store's whole list is not the
    user's range: under a filter the store's list holds cards the user cannot
    see, and a range built on that index pastes most of the day.
  - **The panel's state lives apart from its window.** `XClipboardPanelModel`
    holds the scope, the page, the selection with its click order, the menu, and
    every action, against `XClipboardPanelActions` alone. The window keeps the
    `NSPanel`, the key monitors, and the palette. This is what let the reported
    defect be reproduced and fixed in the suite, which has no screen, no
    pasteboard, and no Accessibility grant.
- Consequences:
  - `./build.sh --test-suite=x-clipboard` covers scope paging, an append
    answered after the scope changed, a page that answers late, the menu model
    for every card kind and selection, every row's action, the pinned order and
    the promotion stamp, the path rules, and the decode of an index written
    before `Top` existed.
  - The panel's selection is an ordered list of card ids, bounded as before, so
    "in selection order" has a meaning; a set did not have one.
  - Two fields were added to the stored record, so `XClipboardRecord` decodes by
    hand with `decodeIfPresent`: an index written before the promotion keys
    existed is a pin that was never promoted, not a broken day.
  - The scope's own count is the footer's number, so a card count that disagrees
    with the chips is now a visible defect rather than a race.
