// Generated from the LEGAL/*.md files. Edit those, then run
// ./scripts/sync-legal.sh to refresh this file.

enum LegalText {

    static let privacy = #"""
# ARC Privacy Policy

Effective 12 December 2026

ARC ("the app") is made by Rishit Rebant ("I", "me"). This policy explains what ARC does with information on your Mac.

## The short version

- ARC runs on your Mac. I run no servers for it, and I do not collect, receive, sell or share your personal data.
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

## What leaves your Mac

Only two things, both sent directly from your Mac to a third party. I do not receive any of it.

1. **Update checks.** ARC uses the Sparkle framework to ask GitHub (github.com/rishitrebant/arc) for a small file that lists the newest version, and downloads updates from there. Like any website, GitHub receives your IP address and standard request details such as the app name and version and your macOS version. See GitHub's Privacy Statement. You can turn automatic checks off in Settings, About.
2. **Website icons.** When ARC shows a video from a website, it may request that site's icon from the site, which sees your IP address like any page visit.

Apple Music and Spotify handle their own data. ARC only talks to those apps on your Mac.

## Permissions

macOS asks before ARC can use Bluetooth, Calendars, Camera, Automation (Apple Events), Accessibility, Input Monitoring, Screen Recording, the Downloads folder, Focus status and your Media & Apple Music library. You can change any of them in System Settings, Privacy & Security. A feature that needs a permission just does not work without it.

## Children

ARC is not directed at children and collects no data from anyone.

## Your rights

I hold no personal data about you, so there is nothing for me to access, correct, export or delete. If data protection law such as the GDPR, the UK GDPR or the CCPA applies to you, those rights are unchanged; I have no personal data to apply them to. To remove everything ARC stored on your Mac, quit ARC, delete the app and delete its preferences file, ~/Library/Preferences/com.island.app.plist.

## Changes

I may update this policy in a new version of ARC. The date at the top will change, and the copy in the app (Settings, Privacy & Legal) is always the one that matches your version.

## Contact

Rishit Rebant, rishitrebant07@gmail.com

"""#

    static let terms = #"""
# ARC Terms of Use

Effective 12 December 2026

By installing or using ARC you agree to these terms. If you do not agree, do not use ARC.

## Licence

I grant you a personal, non-exclusive, non-transferable licence to install and use ARC on Macs you own or control. All rights not expressly granted are reserved.

## What you may not do

- Copy, sell, rent, sublicense or redistribute ARC, except where a licence in THIRD_PARTY_NOTICES allows it for the included components.
- Reverse engineer, decompile or modify ARC, except as the law allows despite this restriction.
- Remove copyright, trademark or licence notices.
- Use ARC to break the law or to infringe anyone's rights.

## Third-party services and names

ARC works with Apple Music, Spotify, YouTube in a web browser, Keynote and Numbers, AirDrop, and macOS features. Apple, Apple Music, AirDrop, AirPods, Keynote, Numbers, Mac, MacBook, macOS and Safari are trademarks of Apple Inc. Spotify is a trademark of Spotify AB. YouTube is a trademark of Google LLC. All other names belong to their owners. ARC is independent: it is not made, sponsored or endorsed by any of them. You are responsible for following the terms of the services you use through ARC.

## How ARC works with macOS

ARC uses system features that Apple does not document for third parties, such as the Now Playing service and display brightness. A macOS update can change or stop them, and some ARC features may stop working until ARC is updated. ARC asks for macOS permissions only for the features that need them.

## Updates

ARC can check for and install updates, as described in the Privacy Policy. You can turn automatic checks off.

## No warranty

ARC is provided "as is" and "as available", without warranties of any kind, express or implied, including merchantability, fitness for a particular purpose and non-infringement. I do not promise that ARC will be uninterrupted, error-free or secure, or that it will work with every Mac, display or macOS version.

## Limitation of liability

To the fullest extent the law allows, I am not liable for any indirect, incidental, special, consequential or punitive damages, or for loss of data, profits or use, arising from your use of ARC. My total liability for any claim is limited to the amount you paid for ARC, or zero if you paid nothing. Nothing in these terms limits liability that cannot be limited by law, such as for death or personal injury caused by negligence, or for fraud.

## Ending these terms

These terms end if you stop using ARC and delete it. I may end your licence if you break these terms.

## Changes

I may update these terms in a new version of ARC. Using the new version means you accept them.

## Governing law

These terms are governed by the laws of India, and courts there have jurisdiction, unless your local consumer law says otherwise.

## Contact

Rishit Rebant, quixoticleopard434@gmail.com

"""#

    static let notices = #"""
# Third-party notices

ARC includes the following third-party software and uses the following third-party assets. Their licences are reproduced as they require.

## Sparkle

Update framework. Used under the MIT licence, with its bundled components.

```
Copyright (c) 2006-2013 Andy Matuschak.
Copyright (c) 2009-2013 Elgato Systems GmbH.
Copyright (c) 2011-2014 Kornel Lesiński.
Copyright (c) 2015-2017 Mayur Pawashe.
Copyright (c) 2014 C.W. Betts.
Copyright (c) 2014 Petroules Corporation.
Copyright (c) 2014 Big Nerd Ranch.
All rights reserved.

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

=================
EXTERNAL LICENSES
=================

bspatch.c and bsdiff.c, from bsdiff 4.3 <http://www.daemonology.net/bsdiff/>:

Copyright 2003-2005 Colin Percival
All rights reserved

Redistribution and use in source and binary forms, with or without
modification, are permitted providing that the following conditions 
are met:
1. Redistributions of source code must retain the above copyright
   notice, this list of conditions and the following disclaimer.
2. Redistributions in binary form must reproduce the above copyright
   notice, this list of conditions and the following disclaimer in the
   documentation and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE AUTHOR ``AS IS'' AND ANY EXPRESS OR
IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY
DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT,
STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING
IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
POSSIBILITY OF SUCH DAMAGE.

--

sais.c and sais.h, from sais-lite (2010/08/07) <https://sites.google.com/site/yuta256/sais>:

The sais-lite copyright is as follows:

Copyright (c) 2008-2010 Yuta Mori All Rights Reserved.

Permission is hereby granted, free of charge, to any person
obtaining a copy of this software and associated documentation
files (the "Software"), to deal in the Software without
restriction, including without limitation the rights to use,
copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the
Software is furnished to do so, subject to the following
conditions:

The above copyright notice and this permission notice shall be
included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES
OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
OTHER DEALINGS IN THE SOFTWARE.

--

Portable C implementation of Ed25519, from https://github.com/orlp/ed25519

Copyright (c) 2015 Orson Peters <orsonpeters@gmail.com>

This software is provided 'as-is', without any express or implied warranty. In no event will the
authors be held liable for any damages arising from the use of this software.

Permission is granted to anyone to use this software for any purpose, including commercial
applications, and to alter it and redistribute it freely, subject to the following restrictions:

1. The origin of this software must not be misrepresented; you must not claim that you wrote the
   original software. If you use this software in a product, an acknowledgment in the product
   documentation would be appreciated but is not required.

2. Altered source versions must be plainly marked as such, and must not be misrepresented as
   being the original software.

3. This notice may not be removed or altered from any source distribution.

--

SUSignatureVerifier.m:

Copyright (c) 2011 Mark Hamlin.

All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted providing that the following conditions
are met:
1. Redistributions of source code must retain the above copyright
   notice, this list of conditions and the following disclaimer.
2. Redistributions in binary form must reproduce the above copyright
   notice, this list of conditions and the following disclaimer in the
   documentation and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE AUTHOR ``AS IS'' AND ANY EXPRESS OR
IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY
DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT,
STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING
IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
POSSIBILITY OF SUCH DAMAGE.
```

## mediaremote-adapter

Perl script and MediaRemoteAdapter framework by Jonas van den Berg, used to read what is playing. Used under the BSD 3-Clause licence.

```
Copyright (c) 2025 Jonas van den Berg
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this
   list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice,
   this list of conditions and the following disclaimer in the documentation
   and/or other materials provided with the distribution.

3. Neither the name of the copyright holder nor the names of its contributors
   may be used to endorse or promote products derived from this software
   without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE
FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

## SF Symbols

Icons in ARC's interface are SF Symbols, which are Apple's and are used under the SF Symbols licence.

## Apple Music, Spotify and other logos

The Apple Music icon is read from the app installed on your Mac and shown to identify it. Spotify, YouTube and other names are trademarks of their owners and are used only to identify them.

"""#
}
