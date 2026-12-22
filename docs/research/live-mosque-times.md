# Can the app fetch the home mosque's times live? (Mawaqit / Smart Mosque / other)

Research for [#9](https://github.com/mohmmadsbeeh/MyPrayer/issues/9). Feeds the decision in #10.
Checked 2026-12-22. Per the ticket, no page on mawaqit.net was fetched (its robots.txt blocks
Anthropic crawlers). The Mawaqit findings come from Mawaqit's own public GitHub repositories and
package registries, which state the same rules.

## Short answer

Technically yes: Mawaqit has a real JSON API that returns a mosque's whole year of adhan **and**
iqama times in one call. But Mawaqit says in writing that using it outside its own apps is **not
authorized** without its permission, and it now actively makes scraping its mosque pages harder.
So: **wait for the API authorization the owner already asked for**, and keep the screenshot/OCR
import (maybe improved) until then. Smart Mosque / Smart Azan has no public API or data feed.

## 1. Mawaqit

### The API exists, and Mawaqit now publishes official clients for it

- Mawaqit publishes an official Python library, `mawaqit` on PyPI ("The official Python library
  for the MAWAQIT API"), source at [mawaqit/mawaqit-py](https://github.com/mawaqit/mawaqit-py), and
  an official TypeScript one, `@mawaqit/sdk`, at [mawaqit/mawaqit-js](https://github.com/mawaqit/mawaqit-js).
  Both are generated from a private OpenAPI spec (`mawaqit/api-spec` v0.5.3, per
  [`codegen/spec.json`](https://github.com/mawaqit/mawaqit-py/blob/main/codegen/spec.json)).
- Base URL `https://mawaqit.net/api`, token sent in the `Api-Access-Token` header
  ([`_base_client.py`](https://github.com/mawaqit/mawaqit-py/blob/main/src/mawaqit/_base_client.py)).
- How to get a token: `POST /2.0/me` with the email and password of a (free) Mawaqit account
  (HTTP Basic). The token "is created on the first call and stays the same afterwards"
  ([`resources/auth.py`](https://github.com/mawaqit/mawaqit-py/blob/main/src/mawaqit/resources/auth.py)).
  The account's email must be confirmed first, otherwise requests get HTTP 401
  ([HA issue #188](https://github.com/mawaqit/home-assistant/issues/188)).
- Endpoints ([`resources/mosques.py`](https://github.com/mawaqit/mawaqit-py/blob/main/src/mawaqit/resources/mosques.py)):

  | Endpoint | Returns |
  | --- | --- |
  | `GET /2.0/mosque/search?word=…` or `?lat=…&lon=…` | Mosques (with `uuid`) |
  | `GET /3.0/mosque/{mosqueId}` | Mosque summary by numeric ID, with its UUID |
  | `GET /2.0/mosque/{uuid}/prayer-times` | **Whole year**: `calendar` (adhan) + `iqamaCalendar`, time zone, Jumu'a, Hijri settings |
  | `GET /3.0/mosque/{uuid}/hijri-date` | Hijri adjustment |
  | `GET /3.0/mosque/{uuid}/config` | Screen settings |
  | `GET /3.0/mosque/{uuid}/flash-message` | Scrolling message |

- Iqama values are either `HH:MM` or an offset like `+10`; some mosques have 7 daily times
  (Sabah used as Fajr); an Isha after midnight belongs to the previous day
  ([mawaqit-py README](https://github.com/mawaqit/mawaqit-py#prayer-times-of-a-day)).
- Accounts have an API-call **quota**: HTTP 403 means "The account used all its API calls, or
  the request was blocked" ([README, Errors](https://github.com/mawaqit/mawaqit-py#errors)).

### The terms: not authorized for third-party apps

Both official libraries open with this warning
([mawaqit-py](https://github.com/mawaqit/mawaqit-py#readme), [mawaqit-js](https://github.com/mawaqit/mawaqit-js#readme)):

> **Use of the MAWAQIT API is not authorized outside of the official MAWAQIT applications.**
> This library is published for transparency and for the projects of MAWAQIT. Do not use it to
> access the API from a third-party application, script or service: the API may block such
> access without notice.

And the license section: "The license covers the code of this library, not access to the MAWAQIT
API, which requires an authorization from MAWAQIT. Questions: support@mawaqit.net"
([README, License](https://github.com/mawaqit/mawaqit-py#license)). There is no public developer
portal or self-service key; the email above is the documented path, which matches the request
the owner already sent.

A Mawaqit maintainer also told a third-party Home Assistant add-on: "We'd rather not call the
MAWAQIT API from other add-ons: the integration's calendar and sensors are the intended source for
prayer times" ([HA issue #183](https://github.com/mawaqit/home-assistant/issues/183)).

### Public integrations and how they get the data

| Project | How | Allowed? |
| --- | --- | --- |
| [mawaqit/home-assistant](https://github.com/mawaqit/home-assistant) (official, Mawaqit org) | User's Mawaqit email/password -> token, then the API via `mawaqit==2.7.0`. Fetches the whole year at start, then every 12 h; Hijri and flash message hourly; retries every 15 min ([README, Data updates](https://github.com/mawaqit/home-assistant#data-updates)) | Yes, it is one of Mawaqit's own projects |
| [mrsofiane/mawaqit-api](https://github.com/mrsofiane/mawaqit-api) (community, MIT) | **Scrapes** the public mosque page. As of Dec 2026 the page embeds the data as an obfuscated `screen-payload` (XOR with a key hidden in Mawaqit's JS bundle); the scraper now digs the key out of the bundle ([commit 72465c9](https://github.com/mrsofiane/mawaqit-api/commit/72465c9), [`scraping/script.py`](https://github.com/mrsofiane/mawaqit-api/blob/main/scraping/script.py)). The author calls it a workaround "because mawaqit.net doesn't currently provide an official API" ([issue #19](https://github.com/mrsofiane/mawaqit-api/issues/19)) | Not authorized; Mawaqit is actively obfuscating |
| [maxencelobry/mawaqit](https://github.com/maxencelobry/mawaqit) (JS wrapper) | Reads the old plain `confData` variable from the mosque page HTML ([`dist/fetch.js`](https://github.com/maxencelobry/mawaqit/blob/main/dist/fetch.js)); the page now ships the obfuscated payload instead (row above) | Not authorized; likely broken now |
| [iouss/alexa-mawaqit](https://github.com/iouss/alexa-mawaqit) (community Alexa skill, 2023) | Calls `mawaqit.net/api/2.0` directly ([`lambda/api.js`](https://github.com/iouss/alexa-mawaqit/blob/main/lambda/api.js)) | Not authorized under the current notice |

## 2. Smart Mosque / Smart Azan and similar displays

- **Smart Azan / Smart Mosque** (smartazan.com, one developer, App Store "Smart Mosque"): links
  Alexa speakers to a mosque so "the Azan will play exactly at your mosque's prayer times"; users
  can add a mosque "with azan times" themselves ([Smart Mosque page](https://www.smartazan.com/alexa/SmartMosque),
  [App Store](https://apps.apple.com/app/id6747934496)). Its [FAQ](https://www.smartazan.com/faq) says
  Smart Mosque only manages **azan** times. No API, JSON, iCal or developer docs are published, and
  the source of the mosque times isn't stated (user-entered, possibly synced). Not usable as a
  source, and it would add no iqama data.
- Other mosque-display platforms do expose data, but only matter if the mosque uses them: My-Masjid
  (`time.my-masjid.com/api`, unauthenticated JSON for a full year), MasjidBox (official "shareable
  iCal" links generated by the mosque admin; its widget API is not public), Masjidal. Documented
  in a third-party project's provider notes
  ([iqamah `mymasjid_status.md`](https://github.com/hasan1239/iqamah/blob/main/providers/mymasjid_status.md),
  [`masjidbox_status.md`](https://github.com/hasan1239/iqamah/blob/main/providers/masjidbox_status.md)).
  Not relevant while the mosque publishes on Mawaqit.

## 3. Other options

- **iCal / shared calendar**: Mawaqit doesn't publish a public iCal feed that could be found from
  outside its site. The official Home Assistant integration builds a calendar, but only inside a
  Home Assistant server, which this app doesn't have.
- **Yearly timetable from the mosque**: many mosques hand out or post a printed/PDF year
  timetable. Importing it once (PDF/CSV/photo) is legal and works offline, but iqama changes
  during the year would still need a manual fix.
- **Reading the Mawaqit iOS app's data**: not possible; iOS sandboxing keeps apps' data apart.
  A screenshot (today's flow) or a Share Sheet / Shortcuts action is the only bridge.

## 4. Scraping from the owner's phone

- **Feasible**: one request a day from one phone is light, and the HTML route works without an
  account.
- **Not allowed**: Mawaqit says no third-party access without authorization, and the Dec 2026
  payload obfuscation shows it is actively working against scraping.
- **Fragile**: the scraper above had to be fixed several times in 2026 for page moves and the
  new encoding ([commit history](https://github.com/mrsofiane/mawaqit-api/commits/main/scraping/script.py)).
  Each change would break the app until an update ships, which is bad for a sideloaded/personal
  build.
- **Risk to the owner**: it could hurt the pending API request, and Mawaqit "may block such access
  without notice". Not recommended.

## Ranked options

| # | Option | Feasibility | Terms | Effort | Reliability |
| --- | --- | --- | --- | --- | --- |
| 1 | **Official Mawaqit API, once Mawaqit grants written authorization** (token from the owner's own confirmed account or a key they issue). Fetch `prayer-times` for the mosque UUID: whole year, adhan + iqama; refresh every 12 h like the official HA integration and keep the last copy offline | High, endpoints known | OK **only** with authorization | Medium (URLSession client, token in Keychain, map `calendar`/`iqamaCalendar` incl. `+N` offsets, 7-time days, after-midnight Isha) | High; mind the per-account quota |
| 2 | **Keep screenshot OCR, make it smoother** (share a screenshot straight from the Mawaqit app via a Share Extension or Shortcut; detect when today's times differ) | High, already built | Fine | Low | Medium; manual, but local |
| 3 | **Import a full-year timetable** from the mosque (PDF/CSV/photo) once a year, with manual edits for iqama changes | Medium (needs the mosque to publish one) | Fine | Medium (new parser) | Medium |
| 4 | Scrape the public Mawaqit mosque page on-device | Works today | **Not allowed**; actively obfuscated | Medium, plus ongoing fixes | Low |
| 5 | Smart Mosque / Smart Azan | No API or feed | n/a | n/a | n/a |

**Recommendation for #10**: build the API client behind a switch only after Mawaqit says yes
(option 1), with OCR (option 2) as the fallback and the offline source when the network or API
fails. Don't ship scraping. If Mawaqit replies, ask them explicitly whether a personal,
single-user iOS app may use the owner's own account token, which calls and how often are allowed,
and what the quota is.
