# Console on your phone

Turn Stim+ off from your phone while your Mac's lid is closed, so it can sleep. Stim & Stim+ both switch on and off, on any network.

## Use

1. Click the QR code beside **Power** in [Console](https://github.com/traf/console), and scan it with your phone's camera
2. On iPhone, tap Share, then **Add to Home Screen**

To unlink a phone, click the QR code again.

Your Mac has to be awake to hear from your phone. With the lid closed, that means while Stim+ is on. Turning it off puts your Mac to sleep a moment later, unless it's using an external display, and it can't be turned back on from your phone until your Mac wakes.

## How it works

- `web/` is the app on the phone. `theme.css` comes from the Mac app's design tokens: `scripts/phone.sh` writes it
- `relay/` is a Cloudflare Worker that serves it and passes messages between a phone and its Mac
- Both call the relay, so nothing listens on your Mac. Messages are encrypted from end to end, and the relay has no key
- A code is 8 characters, and works once, for five minutes, only while it's on screen. The relay never sees it, only a slow hash of it that says where your Mac is. After that, the phone has a key of its own
- A phone can switch Stim & Stim+, just as you can on your Mac, and nothing else
- It follows the theme, appearance and toggle color picked on your Mac

## Develop

```bash
npm ci
npm run dev   # http://localhost:8787
npm test
```

Maintainers only: `npm run deploy`.
