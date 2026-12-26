# Dictionary and translation

The app looks up single words in dictionaries you install. It has no
sentence or page translator. For a full sentence, copy the text into a
translator.

The dictionary is stored on each device, so set up each one.

## Set up

1. Open **Settings > Dictionaries & audio**.
2. Set **Dictionary language** to the language you **read** (for Japanese
   manga, **Japanese**, not English).
3. Add a dictionary:
   - Download a Yomitan-format ZIP, such as Jitendex for Japanese to English,
     and choose **Import Yomitan dictionary**.
   - **Not merged yet ([#2](https://github.com/Wornox/Mangatan/pull/2)):**
     press **Download Jitendex** and wait for "Jitendex is ready".
4. Check that the dictionary is switched on in the list.
5. Open **Dictionary popup**, set **Lookup trigger** to **Left click** (this
   also covers tapping) and check that **Show OCR in reader** is on.

Test it: open **Dictionary** and type 食べた. You should see 食べる, "to eat".

## Look up a word while reading

1. Open a chapter and wait for the OCR counter in the top right to
   disappear.
2. Click or tap the **first character** of a word. The app reads forward from
   that character.
3. The popup shows the word, its reading and its meanings. Tap words inside
   it to look them up too.

On a desktop, **Lookup text on hover** opens the popup under the mouse.
Lookup can also be bound to Shift or the middle mouse button.

## Copy and translate a sentence

> **Not merged yet ([#2](https://github.com/Wornox/Mangatan/pull/2)):** a
> click or tap on recognized text also copies the whole bubble and shows
> "Copied". From build 238 a finger tap always copies and opens the popup;
> **Lookup trigger** and **Lookup text on hover** then apply to the mouse
> only. This has not been tried on a phone yet.

- **Windows:** copy a bubble, then paste into a translator in your browser.
- **Android:** in Google Translate, turn on **Tap to Translate** and allow it
  to show over other apps. Copy a bubble, then tap the floating icon. See
  [Google's steps](https://support.google.com/translate/answer/6350658).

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
| OCR never runs for one source | Match the source's language with the profile's language |
