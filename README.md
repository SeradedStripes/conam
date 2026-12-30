# Conam

**An anonymous, community-driven platform for discussion, media sharing and communication.**

Conam is a single-instance platform combining traditional imageboard-style discussion, microblogging, voice calls, direct messaging and a community-curated sticker collection.

It is designed around anonymous participation, optional accounts, minimal data retention and a deliberately simple permission system.

## Core Philosophy

- Anonymous participation by default.
- Accounts are optional.
- Minimal data collection and retention.
- No behavioural profiling for recommendations.
- No paid moderation privileges.
- Community-driven media and sticker collection.
- A simple interface without unnecessary customization.
- One permanent community instance, not a federated network.

## Features

### 1. Boards

Boards are for topic-specific discussions.

Initial boards:

| Board | Purpose |
|---|---|
| `/a/` | Anime & Manga |
| `/r/` | Rakugaki |
| `/p/` | Politics |
| `/b/` | Random |
| `/n/` | Nature and animals |
| `/s/` | Sports |
| `/v/` | Video games |
| `/l/` | Literature |
| `/m/` | Music |
| `/do/` | Donor-exclusive thread creation |
| `/don/` | Mafia-related discussions |
| `/cal/` | Public voice calls and discussions |

Boards have their own thread limits and ranking behaviour.

#### Thread lifecycle

Threads are temporary rather than permanently archived.

- Each board has a maximum of 120 active thread slots.
- New threads enter around the middle of the ranking.
- Activity increases a thread's ranking.
- Inactivity causes its ranking to decay.
- Threads eventually leave the active collection and are deleted.

There is no thread archive.

### 2. Anonymous Accounts

An account is not required to use Conam.

Optional accounts use a simple identifier and password system.

- A numeric account ID is generated.
- Users choose their own password.
- Public aliases are optional.
- Account IDs are displayed alongside aliases.

Example identities:

| Account type | Display |
|---|---|
| Anonymous visitor | `Anonymous - 0000000000` |
| Account without alias | `Anonymous - 1234567890` |
| Account with alias | `quietfox839 - 1234567890` |

Passwords are securely hashed. Optional passkey authentication may also be supported.

#### Verification

Users can voluntarily request identity verification.

A verified badge indicates that CONAM has verified the identity claimed by the account. Verification does not automatically mean that an account is officially authorized to represent an organization or public figure.

Verification is free.

### 3. Feed

A microblogging feed is included alongside its traditional boards.

Users can publish short posts with optional media.  
The feed also consists of general threads from across all boards.

The feed supports:

- Likes.
- Dislikes.
- Interested.
- Uninterested.
- Replies.
- Reposts.

Anonymous visitors receive a feed consisting primarily of popular posts, with newer posts mixed in.

Signed-in users receive recommendations based on explicit feedback:

- Likes.
- Dislikes.
- Interested.
- Uninterested.

We do not infer interests from browsing behaviour.

### 4. Stickers and GIFs

External GIF search is supported. It uses a configurable provider and exists alongside an internal media collection.

Users can upload:

- PNG
- JPEG
- GIF
- WebP

GIFs can be used directly in posts and replies.

#### Community sticker collection

Frequently used media can become part of the shared sticker collection.

The process:

1. A user uploads or posts media.
2. Other users can like it.
3. Once media receives more than 100 likes, it becomes eligible for the sticker collection.
4. An Owner, Stickerer or authorized bot can review it.
5. An approved sticker receives a unique slug.
6. Everyone can use it through its slug.

Example:

```text
That was unexpected :shocked:
```

The `:shocked:` shortcode renders the corresponding sticker.

Stickers are site-wide and are not restricted to the board where they originated.

Once promoted, a sticker is retained independently of its original post.

### 5. Profiles

Profiles support:

- Optional public aliases.
- Profile pictures.
- Animated GIF profile pictures.
- Profile banners.
- Verification badges.
- Role indicators.

Supported profile media formats include PNG, JPEG, GIF and WebP.

### 6. Voice Calls

WebRTC is used for audio communication.

Video calls are not part of this, however, it may be added later.

#### Public calls: `/cal/`

The `/cal/` board supports two types of threads:

- Normal discussion threads.
- Voice-call threads.

Anyone can join an active public call.  
Joining does not require a microphone. Users can participate as listeners.

A call thread follows these rules:

- At least one participant must be in the call for the thread to remain active.
- Anyone can send messages while someone is in the call.
- When nobody remains in the call, the thread becomes locked.
- Joining an inactive call thread reactivates it.

#### Connection modes

Two connection modes are supported:

**Peer-to-peer (default)**

Participants establish a direct WebRTC connection.

**CONAM relay**

Media passes through a CONAM-operated relay instead of directly between participants. This option is intended for users who do not want to expose their IP address to other participants.

Relay-only mode prevents direct peer connections rather than merely prefering relayed connections.

### 7. Direct Messaging

Private messaging is supported.

Features include:

- One-to-one direct messages.
- Group direct messages.
- Audio calls from direct messages.
- Blocking users.
- Reporting users and messages.

Users can initiate calls directly from DMs.

#### Message retention

Messages are temporary.

Every conversation has a maximum of 1,200 messages.

Messages expire according to whichever condition occurs first:

- 48 hours have passed since the message was created.
- The conversation exceeds 1,200 messages, causing older messages to be removed.

This policy applies to threads and direct messages.

### 8. Message Reports

Users can report messages and other content.

Reported messages receive a temporary moderation hold.

- Reported content can be retained for up to seven days.
- This allows moderators additional time to review reports.
- If a report is resolved earlier, the moderation hold can end earlier.
- Unreviewed content is deleted when its seven-day retention period expires.

Moderation records are separated from ordinary conversation storage.

## Roles and Permissions

There are five roles beyond ordinary account existence.

| Role | Permissions |
|---|---|
| Owner | Full platform control |
| Moderator / Mod | Review reports and moderate user content |
| Stickerer | Review sticker submissions and manage the sticker collection |
| ConamPass | Skip CAPTCHA challenges |
| Donor | Create threads on `/do/` |

Roles are independent. An account can hold multiple roles simultaneously.

### Owner

The Owner has full administrative control.

This role is intended for the platform owner and potentially a very small number of highly trusted hosting partners.

### Moderator

Moderators help review user reports and moderate content.

Moderation is primarily report-driven.

### Stickerer

Stickerers manage the community sticker collection.

Their responsibilities include reviewing eligible submissions, assigning slugs and managing existing stickers.

### ConamPass

ConamPass is an optional paid CAPTCHA exemption.

It does not grant additional moderation privileges or bypass other abuse protections.

### Donor

Donors receive permanent Donor status after making and verifying a donation.

Donor status never expires.

Donors receive access to `/do/`, where only Donors can create threads. Anyone can participate in existing `/do/` threads.

#### SuperDonor (potential future role)

A possible cosmetic-only distinction for recurring donors or users who have contributed substantial amounts.

It would not grant additional permissions.

#### Bot (portential future role)

A bot identifier for bots.

It will most likely be required for all bots and will grant nothing other than idetification of a bots existance.

## Moderation

We aim to maintain a small set of platform rules.

1. Do not post anything illegal.
2. Ensure you meet the applicable age requirements for the content you access, including any required parental permission where legally applicable.
3. Do not post private personal information about other people, or link an anonymous identity to a real identity, without their consent.
4. Do not evade bans or other enforcement actions.
5. Do not impersonate staff or fake verification.
6. Stay on topic for the board, except on /b/.

Community guidelines are recommended for the wellbeing of the community rather than enforced as rules.
The guidelines discourage spam, flooding and raids, advertising and self-promotion where possible, and repeatedly posting copyrighted material you have no right to share.
Violating them alone is not grounds for a ban or other moderation action.

Moderation is primarily human and report-driven.

Automated systems may assist with:

- Detecting prohibited imagery.
- Identifying duplicate media.
- Validating uploads.
- Processing and sanitizing media.
- Organizing moderation queues.

AI may assist moderators and Stickerers, but human review remains important, and required, for context-dependent decisions.

Illegal material will be blocked and appropriately handled, not merely hidden.

## Media Privacy

Uploaded media is processed to remove identifying metadata.

The intended processing includes:

- EXIF metadata.
- GPS coordinates.
- Camera and device information.
- Timestamps.
- Author and creator information.
- Embedded thumbnails.
- Editing and software metadata.

Images are validated using their actual file formats rather than trusting filename extensions.

Media processing must preserve supported animations.

Metadata removal does not guarantee anonymity. Faces, voices, reflections, backgrounds, documents and other visible information can still identify someone.

This privacy option can be disabled.

## Privacy and Data Retention

We aim to collect and retain as little information as reasonably possible.

Design goals include:

- No unnecessary IP-address logging by the application.
- No behavioural advertising or profiling by default.
- No permanent archive of ordinary discussion threads.
- Automatic message expiration.
- Minimal account information.
- Optional external services rather than mandatory third-party accounts.

When Cloudflare proxies a connection, Cloudflare can still process visitor IP addresses. Our own logging and retention policies do not change what external infrastructure providers can observe.

## Advertising and Donations

### Advertising

Advertising is opt-in.

- Disabled by default.
- Users enable it through settings.
- Ad-related scripts and network requests should not load while advertising is disabled.

Third-party advertising providers may have their own data collection practices when enabled.

### Donations

Donations are voluntary.

A verified donation grants permanent Donor status.

Donations help fund infrastructure and hardware, including:

- Electricity.
- Storage.
- Replacement hardware.
- Networking equipment.
- Domains and other operating expenses.

Donations do not purchase moderation authority or administrative control.

## Technical Architecture

This intended to be a single-instance application.

There will be no federation, multi-instance deployment model or independently operated CONAM communities.

| Component | Technology |
|---|---|
| Backend | V |
| Initial database | PostgreSQL |
| Frontend | HTML, CSS and minimal JavaScript |
| Calls | WebRTC |
| Public proxy | Cloudflare |
| Onion access | Tor hidden service |

The frontend is intended to remain lightweight, with most application logic handled by the backend.

For anyone wondering, it will be deployed via [Cairn](https://github.com/SeradedStripes/Cairn).

### Network Architecture

The intended public endpoint is:

```text
conam.kirze.de
```

Tor access is provided separately

## License

Conam is licensed under AGPL-3.0, see [LICENSE.md](LICENSE.md) for more information.