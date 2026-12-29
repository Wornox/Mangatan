# Tap to look up and copy

Tap Japanese text on a manga page to see what a word means, to translate the
whole sentence, and to copy the speech bubble.

## Set up

Do this once on each device.

1. Open **Settings > Dictionaries & audio** and press **Download Jitendex**.
   Wait for "Jitendex is ready" (about 40 MB).
2. Check that **Dictionary language** is **Japanese** and that Jitendex is
   switched on in the list.
3. In **Dictionary popup**, check that **Show OCR in reader** is on.

A finger needs nothing else. **Lookup trigger** and **Look up words on hover**
are for a mouse and keyboard.

## Use it

Open a chapter and wait for the OCR counter in the top right to disappear. With
**OCR trigger** on **Manual**, first pick **Current page OCR** or **Whole
chapter OCR** in [the OCR menu](ocr.md#the-ocr-menu-in-the-reader).

| What you do | What happens |
| --- | --- |
| Tap the first character of a word | The popup shows its meanings, and the bubble is copied ("Copied") |
| Tap another word | The popup changes to that word |
| Turn the mouse wheel over the popup | The popup scrolls. The page behind it stays where it is |
| Tap the same character again | The popup closes, and nothing is copied |
| Click with the mouse | The same as a tap, with **Lookup trigger** on **Left click** |
| Click with **Look up words on hover** on | Copies only. The popup follows the mouse |
| Click with the trigger on Shift or middle click | Copies only. Hold Shift or the middle button to look up |
| Hold a finger on the page | Opens the page menu, on text too |

## Translate the whole sentence

1. Tap a word, then press **Translate whole sentence** at the bottom of the
   popup.
2. The popup shows the sentence, its English translation, and then every word
   in order: its reading, dictionary form, word type, how it was changed (such
   as "negative") and its first meanings.
3. Tap a word in the list for its full dictionary entry.
4. Press **Back to the word** to return.

It needs no account. The translation comes from Google Translate, so pressing
the button sends that bubble's text to Google and needs the internet. The words
come from your installed dictionary and also work offline.

- Google can get names and short lines wrong. Compare it with the words.
- Names are usually not in the dictionary, so they can be split into single
  characters or left out.
- The word list shows a word's usual meanings, not the one meant here.
- The button is there for manga pages, recognized video text and
  [subtitles](video-player.md#look-up-and-translate-subtitles). Text that is
  already English has none.

## If it does not work

| What you see | What to do |
| --- | --- |
| "No dictionary results found" | Tap the first character of the word. Names and sound effects are often missing |
| "No dictionaries installed" | Press **Download Jitendex** on this device |
| "Could not translate the sentence" | Check your internet connection and press **Retry**. The word list still works |
| "Copied" and nothing else | You tapped punctuation, or the app is older than build 238, where hover or another trigger stopped taps from looking up |
| The page turns or the toolbar opens | No text was recognized there. Check **Show OCR in reader** and that OCR has finished. After **Remove OCR**, or with the **Manual** trigger, pick **Current page OCR** in the OCR menu |
