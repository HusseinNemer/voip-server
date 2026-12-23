# VoIP Server

A phone system that makes audio and video calls straight from the browser. Kamailio connects the calls and RTPengine carries the sound and picture.

![The browser phone calling another extension, with the delay meter on the right](assets/browser-phone.png)

> A university lab project. The addresses and passwords in this repository are placeholders.

## What it does

- Registers extensions from a web page, with nothing to install
- Makes audio and video calls between two browsers, on a laptop or a phone
- Shows a live delay meter: network round trip, audio and video buffers, and video decode time
- Encrypts the signaling (secure WebSocket) and the media (DTLS-SRTP)

## How it works

```mermaid
flowchart LR
    A[Browser A] <-->|SIP over secure WebSocket| K[Kamailio]
    B[Browser B] <-->|SIP over secure WebSocket| K
    K --- D[(MySQL)]
    K -->|control| R[RTPengine]
    A <-->|audio and video| R
    R <-->|audio and video| B
```

1. Nginx serves the phone page over HTTPS.
2. The browser registers, and Kamailio checks the account in MySQL.
3. On a call, Kamailio finds the other browser and asks RTPengine to relay the media.
4. RTPengine passes the sound and picture between the two sides.

Kamailio never touches the sound. It only handles the signaling.

## Problems I hit, and the fixes

| Problem | Cause | Fix |
|:--|:--|:--|
| Video froze during calls | The kernel dropped 2,523 UDP packets because a receive buffer was full | Raised the UDP buffer size. No new drops in the next test call. |
| Calls failed after a page reload | Kamailio still had the old, closed connection saved | Remove a contact when its connection closes, and keep only the newest one |
| Kamailio failed at boot | It started before MySQL was ready | Made the service wait for MySQL |
| 1 to 2 seconds of delay | One Wi-Fi radio was running a hotspot and the home network together | Moved the phones back to the home Wi-Fi |

After the last fix, a two-phone HD test call on the home network had a 26 ms average round trip and no packet loss.

## What is in this repository

| Folder | What it holds |
|:--|:--|
| `web/` | The browser phone: one HTML page that uses JsSIP |
| `config/` | My settings for Kamailio, RTPengine, Nginx and the kernel. The `.diff` files show only what I changed from the default. |
| `scripts/` | Apply the Kamailio edits, raise the UDP buffers, move the server to a new IP address |

## How to run

You need an Ubuntu 24.04 machine with Kamailio, RTPengine, MySQL and Nginx installed.

1. Replace `192.168.1.10` with your server address in `web/`, `config/` and `scripts/`, and `CHANGE_ME` with your own database password.
2. Create a self-signed certificate at the paths shown in `config/tls.cfg`.
3. Keep a copy of the default Kamailio file, then apply the edits:
   ```bash
   sudo cp -a /etc/kamailio/kamailio.cfg /etc/kamailio/kamailio.cfg.orig
   sudo python3 scripts/setup-kamailio.py
   ```
4. Apply the other files in `config/`, create the database with `kamdbctl create`, and add users with `kamctl add`.
5. Build JsSIP and copy the page to the web server:
   ```bash
   cd web && npm install && npm run build
   sudo cp index.html jssip.min.js /var/www/html/
   ```
6. Open `https://YOUR_SERVER:7443` once and accept the certificate, then open `https://YOUR_SERVER`.

This is a lab setup with a self-signed certificate. Do not put it on the open internet as it is.

## Tech

Kamailio 5.7 · RTPengine 11.5 · MySQL 8 · Nginx · JsSIP · WebRTC · Ubuntu 24.04 · Wireshark

## What I learned

- Signaling and media are two separate paths. Knowing which one is broken saves hours.
- Measure before you change anything. The delay meter and Wireshark showed that the server was not the slow part.
- A service that works by hand can still fail at boot, so always test a restart.

I used AI tools to help with the phone page and with troubleshooting.

---

Built by [Hussein Al Nemer](https://github.com/HusseinNemer) · [heliocastle.com](https://heliocastle.com)
