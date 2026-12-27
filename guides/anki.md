# Anki

Turn a looked-up word into an Anki card with its sentence, picture and audio.

## Set up (desktop and Android)

1. Run Anki with the **AnkiConnect** add-on on a computer the device can
   reach.
2. Open **Settings > Dictionaries & audio > Anki** and turn on **Enable Anki
   export**.
3. Set **AnkiConnect address**. On the same computer the default
   `http://127.0.0.1:8765` works. From another device use that computer's
   network address.
4. Press **Refresh from Anki**, pick the **Deck** and **Note type**.
5. Under **Field templates**, press **Auto map** and correct what is wrong.

On iOS the app uses AnkiMobile instead: press **Refresh** once to import its
decks and note types.

## Mine a card

Look up a word and press the add button in the popup.

## Options

- **Default tags**, **Sync after adding a note**.
- **Screenshot:** full image, cropped manga image, none, or an animated scene
  from video (desktop only). Video cards can include the sentence audio (MP3
  or Opus), taken from the audio track you are listening to. If the audio
  cannot be recorded, the screenshot is kept.
- **Word audio:** fills `{word-audio}`. Sources are tried from top to bottom;
  add, edit or reorder them.
- **Duplicates:** check them or allow them, over the whole collection, the
  deck with its children, or chosen decks.

Anki settings belong to the dictionary profile.
