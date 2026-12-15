# ARC Privacy Policy

Effective 12 December 2026

ARC ("the app") is made by Rishit Rebant ("I", "me"). This policy explains what ARC does with information on your Mac.

## The short version

- ARC runs on your Mac. Almost everything it does stays on your Mac.
- When you buy ARC or activate a licence, ARC contacts a licence server I operate (see "Licence activation" below). Apart from that, I do not collect, receive, sell or share your personal data.
- There are no accounts, no analytics, no advertising, no tracking and no crash reporting.
- What ARC reads is used only to show you things on your Mac, and you can turn features off.

## What ARC reads, and why

- **What's playing.** Title, artist, artwork and position, from macOS's Now Playing service and, through Apple Events, from Apple Music and Spotify. It is shown on screen and not saved. If you turn on the optional screen saver sharing, it is passed to ARC's own screen saver on the same Mac.
- **Your Apple Music library.** Playlists, songs and albums, read through Apple's iTunesLibrary so you can browse and play them. It stays on your Mac and is not saved or sent anywhere.
- **Calendar events.** Read when needed to show your next meeting and the Calendar page. ARC does not copy or store them.
- **Bluetooth devices.** The names and battery levels of connected accessories.
- **Camera.** A live mirror while the Camera page is open. It is never recorded or saved.
- **Screen content.** Copy Text from the screen, Screenshot and Color Picker look at what is on your screen. Text is recognised on your Mac with Apple's Vision framework. Nothing is saved or sent; screenshots go to your clipboard.
- **Keyboard.** Clean Keys blocks key presses for up to 90 seconds; the keys are discarded, not recorded. The optional "open the clipboard when I paste" setting watches only for the paste shortcut (it needs Input Monitoring); nothing else is read or stored.
- **Clipboard.** Recent copies are kept in memory only, are never written to disk, skip items that password managers mark as concealed, and are gone when ARC quits.
- **Files you drop on the notch.** A copy is kept in a temporary folder on your Mac while it is on the shelf and removed when it expires, is removed or is dragged out. Conversion and compression happen on your Mac. Results are saved next to the original file (or in Downloads). AirDrop uses Apple's own sharing sheet.
- **Downloads folder.** Watched to show download progress. File names and sizes are shown on screen only.
- **Focus status.** Whether a Focus is on, shown on screen.
- **Browser tabs.** To tell whether a video that is playing is on YouTube, ARC reads the titles and addresses of tabs in supported browsers, through Apple Events and with your permission. Nothing is stored or sent.
- **Notes, layout and settings.** Stored on your Mac in ARC's preferences. They never leave your Mac.
- **System information.** Volume, display brightness, battery, and basic system activity, shown in the island.

## Licence activation

When you activate a licence key, and periodically while it stays active, ARC contacts a licence server I operate on Cloudflare Workers. This is the only server I run for ARC.

**What is sent:**
- Your licence key (stored on the server only as a one-way hash).
- A machine identifier derived from your Mac's hardware UUID, hashed so it cannot identify you personally.
- Your Mac's model name (e.g. "MacBook Pro"), so you can tell your devices apart in Settings.
- Your IP address, which any internet connection reveals to the server it contacts.

**What the server does:**
- Checks with the payment provider that the key is valid.
- Records which machines are activated (up to two), so the seat limit works.
- Signs a short-lived token your Mac uses to prove it is licenced, even offline.

**What the server does not do:**
- It does not store your name, email, payment details or any other personal information.
- It has no analytics, tracking or advertising.
- It does not share any of this data with anyone other than the payment provider that issued your key.

If you are using the free trial, ARC does not contact this server at all. The trial is tracked entirely on your Mac, in your Keychain.

You can deactivate a machine at any time in Settings, which removes it from the server.

## What leaves your Mac

Three things:

1. **Licence activation.** Described above. Only when you have a paid licence. The trial does not contact any server.
2. **Update checks.** ARC uses the Sparkle framework to check for new versions and download updates. The server that hosts the update feed receives your IP address and standard request details such as the app name, version and your macOS version. You can turn automatic checks off in Settings, About.
3. **Website icons.** When ARC shows a video from a website, it may request that site's icon from the site, which sees your IP address like any page visit.

Apple Music and Spotify handle their own data. ARC only talks to those apps on your Mac.

## Permissions

macOS asks before ARC can use Bluetooth, Calendars, Camera, Automation (Apple Events), Accessibility, Input Monitoring, Screen Recording, the Downloads folder, Focus status and your Media & Apple Music library. You can change any of them in System Settings, Privacy & Security. A feature that needs a permission just does not work without it.

## Children

ARC is not directed at children and collects no data from anyone.

## Your rights

If you have a paid licence, the licence server holds a hashed machine identifier and your Mac's model name. You can remove this data at any time by deactivating in Settings, which deletes your machine's record from the server. If you do not have a paid licence, I hold no data about you at all.

If data protection law such as the GDPR, the UK GDPR or the CCPA applies to you, your rights under those laws are unchanged. To request deletion of any server-side data, deactivate in Settings or contact me at the address below. To remove everything ARC stored on your Mac, quit ARC, delete the app and delete its preferences file, ~/Library/Preferences/com.island.app.plist.

## Changes

I may update this policy in a new version of ARC. The date at the top will change, and the copy in the app (Settings, Privacy & Legal) is always the one that matches your version.

## Contact

Rishit Rebant, [YOUR CONTACT EMAIL]
