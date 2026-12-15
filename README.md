# DayTally: self-updating countdown & date calculator site

A free website with live "How many days until…?" countdowns for 25 holidays and 4 date calculators.
It rebuilds itself every day on GitHub (free) and is hosted on GitHub Pages (free). It earns money
from ads once you're approved for Google AdSense.

## What's in here

| File | What it does |
|---|---|
| `site.config.json` | Site name, web address, AdSense ID, Google verification code, contact email |
| `events.json` | English holidays. Add more by copying an entry |
| `events-no.json` | Norwegian holidays (the Norwegian section lives at `/no/`) |
| `lang/en.json`, `lang/no.json` | All visible text for each language, including the calculators |
| `build.ps1` | Builds every page into `_site/` |
| `assets/` | Styling, live countdown script, calculator script |
| `.github/workflows/build.yml` | Rebuilds and publishes the site every day automatically |
| `preview.ps1` | Shows the site on your own PC at http://localhost:8080 |

## Put it online (about 15 minutes, $0)

1. **Create a free GitHub account** at github.com.
2. **Create a new public repository** named `daytally` (any name works).
3. **Upload these files**: on the repo page click *Add file → Upload files*, then drag in everything
   from this folder **including the `.github` folder** (skip `_site`). Commit.
   - Tip: Windows Explorer hides folders starting with a dot; turn on *View → Show → Hidden items*.
4. **Turn on Pages**: repo *Settings → Pages → Source: GitHub Actions*.
5. **Edit `site.config.json`** on GitHub (pencil icon): set `baseUrl` to
   `https://YOUR-USERNAME.github.io/daytally` and set your `contactEmail`. Commit.
6. Go to the *Actions* tab and wait for the green check (about 1 minute). Your site is live at the `baseUrl`.

From then on, it rebuilds itself every day at 00:07 UTC. You don't have to do anything.

## Get found on Google (important: no visitors, no money)

1. Open [Google Search Console](https://search.google.com/search-console) and add your site address.
2. Verify ownership (the "HTML tag" method: paste the tag into `build.ps1` inside the `<head>` section of `$shell`).
3. Submit `sitemap.xml` under *Sitemaps*.

New sites take weeks to months to start ranking. Holiday searches spike in the weeks before each
holiday, so traffic will come in waves.

## Turn on ads

1. Apply at [Google AdSense](https://adsense.google.com). AdSense often rejects brand-new sites with
   little traffic. If so, wait a month or two and reapply.
2. Once approved, put your publisher ID (looks like `ca-pub-1234567890123456`) in `adsenseClient`
   in `site.config.json`. The build then adds the AdSense script to every page and creates `ads.txt`.
3. In AdSense, turn on **Auto ads**. Google places the ads itself.

A privacy policy page (required by AdSense) is already included.

**Tip:** AdSense works much better on a custom domain (about $10/year, e.g. `daytally.com`) than on
`github.io`. Set it in *Settings → Pages → Custom domain* and update `baseUrl`.

## Good to know

- **The schedule can pause.** GitHub pauses daily jobs in repos with no activity for 60 days. The
  workflow tries to prevent this automatically, but if GitHub emails you that it was disabled, open
  the *Actions* tab and click *Enable workflow*. Even if it pauses, the countdowns stay correct
  because they're calculated live in each visitor's browser.
- **Adding holidays:** copy an entry in `events.json`. Rules: `fixed` (same date yearly),
  `nth` (e.g. 4th Thursday of November; `n: -1` means last), `easter` (with an `offset` in days).
- **Testing a date:** `./build.ps1 -Today 2027-07-01` builds the site as if it were that day.

## Ideas to grow it

- More events people search for: school holidays, Diwali, Hanukkah, Ramadan, Chinese New Year, summer.
- Other countries' holidays (UK bank holidays, Canada Day, Australia Day) on their own pages.
- More calculators: time zone converter, week number, countdown to a custom date.
