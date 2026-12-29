# OCR (reading text from pictures)

OCR finds the text on manga pages and video frames so you can look it up.

## Turn it on

**Settings > OCR & panel navigation > Show OCR in reader.**

## The OCR menu in the reader

Two buttons in the manga reader open the same menu: the **OCR** button in the
top bar, and **OCR** in the menu of a long press (or left click and hold) on a
page.

| Item | What it does |
| --- | --- |
| **Remove OCR** | Takes the recognized text off the open manga and stops reading it. It stays off, also in its other chapters, until you pick one of the next two or restart the app. Other manga keep theirs |
| **Current page OCR** | Reads one page: the one shown, or the one you pressed |
| **Whole page OCR** | Reads every page of the open chapter, starting from the page shown. This is what the automatic trigger does when you open a chapter |
| **Setting OCR** | Opens the OCR settings: trigger, engine and the rest of this page |

The two reading items work with both triggers and turn **Show OCR in reader**
on if it was off. With the **On tap** trigger, the next chapter needs its own
**Whole page OCR**. The counter in the top right shows the progress.

If a message says the source and the dictionary profile are in different
languages, pick a matching profile first: OCR only reads the profile's
language.

Tapping with two fingers still hides and shows the text everywhere.

## Choose an engine

| Engine | Runs | Notes |
| --- | --- | --- |
| Automatic (default) | Google Lens first, then a local engine | Pages may be sent to Google |
| Google Lens | Google's servers | Needs internet. Pages are sent to Google |
| ScreenAI | On the device, Windows only | Download it (about 72 MB) in **Dictionaries & audio** |
| Apple Vision | On the device, iOS and macOS | |
| Hayai | Your own Hayai server | Needs **Detect text boxes before OCR** and its model |
| Mokuro only | No recognition | Uses Mokuro text prepared in advance |

See [what each engine sends](../docs/ocr_engines.md).

## Options

- **Recognition trigger:** **Automatic** in the background, or **On tap**. With
  **On tap** a page is only read when you ask for it in the OCR menu. Pages read before still
  show their text, and switching to it stops the pages that were waiting.
- **Parallel OCR tasks:** more is faster, uses more power and may hit online
  rate limits.
- **Use Mokuro website OCR:** prefer saved text when a Mokuro source has it.
- **OCR boxes:** opacity, size and outlines.
- **Processing queue:** progress and failed chapters. Tap one to retry.
