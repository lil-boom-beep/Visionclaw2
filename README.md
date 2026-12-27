# Lil Boom

Voice + vision AI for Ray-Ban Meta Gen 2 glasses. Look at something, say **"Lil Boom"**, ask your question.

## 1. Get the app
**Actions** tab → newest green run → download **LilBoom.ipa** at the bottom (sign in to GitHub first).

## 2. Put it on your iPhone (Windows laptop)
1. Install **iTunes** and **iCloud** from Apple's website (not the Microsoft Store), then **Sideloadly**.
2. Plug in the iPhone and tap **Trust**. Drag `LilBoom.ipa` into Sideloadly, sign in with a spare Apple ID, press **Start**.
3. On the iPhone: **Settings → Privacy & Security → Developer Mode** → on (it restarts).
4. **Settings → General → VPN & Device Management** → trust your Apple ID.

Free Apple ID apps expire after 7 days. Run Sideloadly again to renew.

## 3. Unlock your glasses
1. Sign in at [wearables.developer.meta.com](https://wearables.developer.meta.com) and finish the ID check.
2. In the **Meta AI** app: **Settings → App Info** → tap **App version** 5 times → turn on **Developer Mode**.

A glasses firmware update can switch Developer Mode back off.

## 4. First run
1. Open **Lil Boom** → **Connect my glasses**.
2. Tap the **gear** and paste your free key from [aistudio.google.com/apikey](https://aistudio.google.com/apikey).
3. Tap **Start Lil Boom** and allow mic, speech and camera.
4. Say: **"Lil Boom, what is this?"**

After each answer it keeps listening, so just keep talking. Say **"stop"** or **"goodbye"** to end, or stay quiet for about 10 seconds. You can turn this off under the gear.

A chime means it started listening. A soft beep every 5 seconds means the mic is on; change or turn it off under the gear.

## Your own voice
Needs an iPhone 12 or later.
1. **Settings → Accessibility → Personal Voice → Create a Personal Voice**, and read the sentences.
2. On the same screen turn on **Allow Apps to Request to Use**.
3. In Lil Boom: gear → **Talk in my own voice** → allow. Close and reopen the app once.

If iPhone will not play your voice (it may not when Lil Boom is off screen), you hear the normal AI voice instead.

## Using other apps
Tap **Start**, then switch to Instagram, TikTok or anything else; Lil Boom keeps listening. Turn on the **TikTok** switch so their sound stays normal (it listens with the iPhone mic; without it, it uses the glasses mic and other sound drops to call quality). When it hears you it turns other sound down. iPhone does not let a background app pause another app. Texting and Snapchat's last step need Lil Boom on screen.

## iPhone camera
Switch on **iPhone cam** to use the back camera instead of the glasses. iPhone only allows this while Lil Boom is on screen.

## Charts
1. On the iPhone: **Settings → General → Screen Capture** → turn **Full-Screen Previews** off, so screenshots save by themselves.
2. In TradingView, take a screenshot.
3. Say **"Lil Boom, check my chart"**. Allow **Full Access** to Photos when asked.

Or switch on **Charts** and every new screenshot is read by itself. While it is on, every screenshot you take is sent to Google, so switch it off when you are done. It turns itself off when you turn Lil Boom off.

With no recent screenshot it uses the camera, for a chart on another screen. It reads a picture, not a live feed, and can misread prices.

## Trade log and call-outs
**"Lil Boom, log long 2 MNQ"** saves a note on the phone. **"Read my log"** reads today's, **"delete last log"** removes one. Share the file from the gear.

Under the gear, **Market time call-outs** says a heads-up on weekdays at 8:25, 9:25, 9:30, 10:00 and 11:00 New York time while Lil Boom is on. It does not know market holidays.

## Texting
Say **"Lil Boom, text Tony get on the game"**. It reads it back and waits 5 seconds. Say **"no"** or a correction to hold it.

Out of the box the message opens filled in and you tap send. To make it send by itself, create this shortcut once in Apple's **Shortcuts** app:

1. New shortcut, named exactly **Lil Boom Text**.
2. Add **Get Dictionary from Input**.
3. Add **Get Dictionary Value**: key **to**, in **Dictionary**.
4. Add **Get Dictionary Value**: key **message**, in **Dictionary** (the one from step 2).
5. Add **Send Message**: the message is the value from step 4, the recipient is the value from step 3. Turn **Show When Run** off.

Then in Lil Boom: gear, **Send by itself**. The phone has to be unlocked with Lil Boom open. The first time, choose **Always Allow** if Shortcuts asks.

## Snaps
Say **"Lil Boom, snap this"**, wait for the chime, and say **"done"** to stop (60 seconds at most). The video is saved to Photos. Snapchat does not let other apps choose friends or press send, so you tap Snapchat and your streak shortcut yourself. If Snapchat is not in the share list, open Snapchat and pick the video from your Camera Roll.

Each question sends your words and one photo to Google. While it waits for a follow-up, anything it hears can be sent.
