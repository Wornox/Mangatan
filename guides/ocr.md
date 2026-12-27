# OCR (reading text from pictures)

OCR finds the text on manga pages and video frames so you can look it up.

## Turn it on

**Settings > OCR & panel navigation > Show OCR in reader.**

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
  **On tap** a page is only read when you ask for it. Pages read before still
  show their text, and switching to it stops the pages that were waiting.
- **Parallel OCR tasks:** more is faster, uses more power and may hit online
  rate limits.
- **Use Mokuro website OCR:** prefer saved text when a Mokuro source has it.
- **OCR boxes:** opacity, size and outlines.
- **Processing queue:** progress and failed chapters. Tap one to retry.
