# Dictionary and translation

The app looks up words in dictionaries you install. On manga pages,
subtitles and video text, the popup can also translate the whole sentence. See
[tap to look up and copy](tap-to-look-up.md).

The dictionary is stored on each device, so set up each one.

## Set up

1. Open **Settings > Dictionaries & audio**.
2. Set **Dictionary language** to the language you **read** (for Japanese
   manga, **Japanese**, not English).
3. Add a dictionary. For Japanese to English, press **Download Jitendex** and
   wait for "Jitendex is ready". For anything else, download a Yomitan-format
   ZIP and choose **Import Yomitan dictionary**.
4. Check that the dictionary is switched on in the list.
5. Open **Dictionary popup** and check that **Show OCR in reader** is on. For
   a mouse, set **Lookup trigger** to **Left click**. A finger needs nothing
   else.

Test it: open **Dictionary** and type 食べた. You should see 食べる, "to eat".

## Look up a word while reading

1. Open a chapter and wait for the OCR counter in the top right to
   disappear. With **OCR trigger** on **Manual**, start it from
   [the OCR menu](ocr.md#the-ocr-menu-in-the-reader) first.
2. Click or tap the **first character** of a word. The app reads forward from
   that character.
3. The popup shows the word, its reading and its meanings. Tap words inside
   it to look them up too.

On a desktop, **Lookup text on hover** opens the popup under the mouse.
Lookup can also be bound to Shift or the middle mouse button.

## Translate a sentence

A click or tap on recognized text also copies the whole bubble and shows
"Copied".

- **In the app:** tap a word, then press **Translate whole sentence** in the
  popup. It sends that bubble's text to Google Translate.
  [More](tap-to-look-up.md#translate-the-whole-sentence).
- **In a video:** point at a Japanese subtitle and press the same button. See
  [the video player](video-player.md#look-up-and-translate-subtitles).
- **Elsewhere:** paste the copied text into any translator.

## Profiles

A profile holds a language, the enabled dictionaries, their order and the
Anki settings. Create, clone or rename profiles in **Dictionaries & audio**.
A source or a single title can use its own profile (**Set dictionary
profile**). OCR reads in the profile's language, so OCR does not run for a
source in another language.

## Dictionary options

- Drag to set priority. Show, collapse or keep each as a fallback.
- **Dictionary categories** mark dictionaries as monolingual, bilingual or
  excluded for Anki fields.
- **Update dictionaries automatically** or **Check for dictionary updates**.
- Popup size, font size, theme, E-Ink mode, custom CSS, frequency and pitch
  display, lookup history.
- **Hachidori shared library:** use dictionaries served by another computer.
  See [the notes](../docs/hachidori_shared_library.md).

## If it does not work

| What you see | What to change |
| --- | --- |
| "No dictionaries installed" | Add a dictionary on this device |
| "No dictionary results found" | Tap the first character of the word. Names and sound effects are often missing |
| The wrong word | OCR misread it, or you tapped mid-word |
| The page turns instead | Turn on **Show OCR in reader** and check the OCR engine |
| OCR never runs for one source | Match the source's language with the profile's language. If they match, check [**OCR trigger for this manga**](ocr.md#another-trigger-for-one-manga) |
