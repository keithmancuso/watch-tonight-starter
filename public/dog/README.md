# Dog mode files

The Samsung Frame app's Dog mode (`tizen/js/dog.js`) streams these from the website, so changing them needs no TV
reinstall.

## clips/

Short, calm animal footage, played one after another in a shuffled order. From [Coverr](https://coverr.co)
(free licence, no attribution needed), re-encoded to 1080p H.264 with no sound. The names are in `dog.PICTURES`
in `tizen/js/dog.js`; each clip has a `.jpg` still beside it, shown while the first clip loads.

## Voice recordings (voice.json + voice/)

A familiar voice helps more than any music: dogs left alone calmed down to a recording of their owner reading, but not
to a stranger's audiobook. Dog mode plays one recording every 30 to 50 minutes, starting about 8 minutes in, with the
music turned down under it. The voice setting only shows once `voice.json` lists at least one.

**Recording (Riley, or anyone the dogs know):**

1. Open Voice Memos on the iPhone in a quiet room. Hold the phone at about chest height.
2. Read something aloud in your ordinary, calm voice, the way you'd read to a kid: a chapter of a book, a magazine
   article, anything. 5 to 15 minutes is ideal. Say the dogs' names now and then, warmly, but don't call them or say
   things that mean you're coming home ("Where's Buddy?", "Wanna go out?", "Treat!"), or they'll go looking for you.
3. Make two or three different ones on different days, so they don't hear the same thing every time.
4. Share each one (Share → Save to Files, AirDrop to Alex, or upload it in the Watch Tonight project chat).

**Adding one:** `scripts/dog-voice/add.sh <file> Riley "what it is"`, then commit and merge. A Claude thread can do it
from an upload.
