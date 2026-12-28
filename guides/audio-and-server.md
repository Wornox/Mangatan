# Audio language and server of an anime

Most anime sources offer an episode as several streams. Each stream has one
version and comes from one server (also called a mirror):

- **Sub:** the original audio, usually Japanese, with subtitles.
- **Dub:** dubbed audio, usually English.

The **Quality** tab in the player lists them all, for example
`1080p - ZokoAnime [Sub]`. The audio language is therefore chosen by choosing
a stream.

## Which stream plays

1. The version and server you picked for the title.
2. The preferred resolution and bitrate limit, if you set them in the player's
   **Playback** tab.
3. Otherwise the first stream the source lists. Some extensions have their own
   settings for this order: open the title's menu > **Extension settings**.

If an episode does not have the version you picked, the other one plays and a
message says so. If the chosen server does not have it, another one is used.

The app can only offer the servers that the extension returns. The website may
show more.

## Change it while watching

Open the player settings, tab **Audio**, and press **Sub** or **Dub**. The
episode continues where you are, and the choice is kept for that title. The
buttons appear only when the source names the versions.

## Set it for a title

On the anime's page, press **Audio & server**:

- **Audio:** Auto, Sub or Dub.
- **Server:** Auto or one of the known servers. The list fills as you watch.
  **Load servers** asks the source right away.

**Auto** goes back to the source's order. The choice is kept on this device and
is not synced. Changes apply the next time an episode is opened.

## Downloads

A download uses the same choice as streaming. The file holds only the version
it was saved with, so the player cannot switch it. To change it, set the
version under **Audio & server**, delete the download and download it again,
or stream the episode.

The subtitles belong to the version too: a Dub's often hold only signs and
songs. Deleting a downloaded episode deletes everything saved with it: the video, its
subtitles, also ones you added, and parts of an unfinished download. The next
download starts fresh.

If a stream fails, the download tries the other streams of the same version. It
never saves a Dub in place of a Sub. If the source does not have the version you
picked, the download fails with a message.

## When a stream fails

**Switch servers on failure or a 20s stall** (player settings, **Playback**)
tries the other streams of the same version. When none works, the error is
shown, and you can pick the other version yourself.

## Preferred languages

**Settings > Player > Audio > Preferred languages** is something else: it picks
a track inside one video that has several, such as a file of your own. It does
not choose between Sub and Dub. The code for Japanese is `ja`: `ja, en`.
