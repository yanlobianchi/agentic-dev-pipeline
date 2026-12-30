# Screen and screenshots

- Read and check the screen as text (`snapshot`, `eval`), never by
  screenshot. Wait for a condition, not for time. On failure, read `console`
  and `network` and keep the error line.
- Always a headless session:
  `playwright-cli -s=qa-<SLUG> open --config <scratchpad>/pw-hires.json`,
  with the file
  `{"browser":{"launchOptions":{"headless":true},"contextOptions":{"viewport":{"width":1600,"height":900},"deviceScaleFactor":2}}}`.
  The login comes from the profile. At the end,
  `playwright-cli -s=qa-<SLUG> close`.
- A screenshot at the moment that proves the item (message, final state,
  changed data), and one before the action when the before matters:
  `playwright-cli -s=qa-<SLUG> screenshot <ref> --hires --filename=<scratchpad>/qa-<SLUG>/shots/qa-<SLUG>-NN-<what-it-proves>.png`.
  The `<ref>` is the element that proves it (modal, grid, cited rows), with no
  side menu or empty area; with no `<ref>`, the whole screen. An absence step
  (a button or menu that does not show) also shows the user or role. Cite the
  name in the record right away.
- **Clean, readable screenshots:** the `<ref>` never cuts a panel, column or
  text at the edge: check the rightmost column ends whole, and use the
  ancestor that holds the whole grid, without the side menu. In a filter or
  search field, scroll the text to the start (`eval` with
  `el.scrollLeft = 0`) and blur it (`document.activeElement.blur()`); if the
  value still does not fit, it goes whole in the report caption. Text must be
  readable in Jira (a comment at 100% width, about 900 px): crop a dense grid
  to the grid only, with the cited rows, and text smaller than about 11 px in
  the PNG gets a second screenshot of just that region.
- **A screenshot that proves a number:** a TC that states a total, a count or
  "N are missing" shows the proof on screen: a pagination footer with the
  total, a filter that isolates the failing rows, or the row highlighted
  (`eval` with `el.style.outline = '3px solid red'`, on screen only, writing
  no data). When only a script proves it (reading the whole grid), attach the
  script output as text in the report and say in the caption that the
  screenshot is a sample.
- **A paginated list:** show 25 or 50 rows and scroll to the row that proves
  the item. A panel or dialog: open it before the screenshot.
- **A snackbar or toast:** disappears in about 2 s. Take the screenshot 1 to
  1.5 s after the click. If the screenshot misses the message and the network
  shows the response, repeat the action. Conclude "the message does not
  appear" only with a `MutationObserver` or a DOM poll.
- **Personal data:** a screen with personal data returns to the context
  filtered: read the element with `eval`, replacing national id numbers,
  document numbers and long digit runs (card or member numbers) with `***`,
  instead of the `snapshot` of the whole page. In the screenshot, cover the
  region before publishing (Python with Pillow, a filled
  `ImageDraw.rectangle`; without Pillow,
  `convert <shot> -fill black -draw 'rectangle x1,y1 x2,y2' <shot>`). With
  neither, the screenshot does not go into the report, and the TC says why.
- **No `playwright-cli`:** in manual mode, help the person install it. Without
  it, a screen TC is INCONCLUSIVE.
- Before leaving a screen with a changed form, run
  `eval "window.onbeforeunload = null; window.addEventListener('beforeunload', e => e.stopImmediatePropagation(), true)"`.
  The second command silences the warnings registered through
  `addEventListener`. If the "Leave site?" dialog still shows, use
  `dialog-dismiss` and go on in a new tab.
