# KryoDocs

Source for [kalebhawkins.github.io/KryoDocs](https://kalebhawkins.github.io/KryoDocs/): write-ups, notes, and a log of certifications, Hack The Box progress, books, and projects.

Built with [Hugo](https://gohugo.io/) and a custom theme in `layouts/`. Every push to `main` builds the site and deploys it to GitHub Pages through `.github/workflows/deploy.yml`.

## Run locally

Requires Hugo extended 0.170 or later.

```
hugo server
```

The site is served at http://localhost:1313/KryoDocs/ and reloads on save.

## Add content

| To add | Do this |
|---|---|
| A write-up | `hugo new writeups/<name>.md`, write it, set `retired: true` and `draft: false` |
| A note | `hugo new notes/<topic>/<name>.md` |
| A project | Add `content/projects/<name>.md` with `repo: https://github.com/KalebHawkins/<name>` in the front matter, and an entry in `data/projects.yaml` |
| A timeline entry | Append to `data/timeline.yaml` |
| A cert, book, or role | Edit `data/certs.yaml`, `data/books.yaml`, or `data/career.yaml` |
| New stats | Edit `data/stats.yaml` (kryostats will generate it later) |

Projects sort by the last push to their repo, newest first. `scripts/Update-PushDates.ps1` writes that date into each project's `lastmod`. The nightly `update-stats` workflow runs it, or run it yourself with `pwsh scripts/Update-PushDates.ps1`.

The sidebar shows the newest 6 pages of each section and links to the rest. Change the number with `sidebarMax` under `[params]` in `hugo.toml`.

Hack The Box only allows public write-ups for retired content. A write-up without `retired: true` fails the build.

## Layout

| Path | Contents |
|---|---|
| `content/` | Markdown pages: write-ups, notes, projects, section intros |
| `data/` | YAML the home page, journey, and bookshelf are built from |
| `layouts/` | Templates (Go `html/template`) |
| `assets/css/base.css` | Layout and shared components |
| `assets/css/theme.css` | Midnight colours, fonts, and overrides |
| `assets/css/personal.css` | Styles for this site's own panels (journey log, activity grid, bookshelf) |
| `scripts/` | `Update-PushDates.ps1` |
| `archetypes/` | Front matter templates for `hugo new` |
