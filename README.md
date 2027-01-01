# learn_hanzi

A Rails 8 app for tracking Chinese vocabulary (HSK) learning progress using Anki review history.

The core idea: take a user's Anki flashcard collection and a Chinese dictionary (CC-CEDICT), combine them, and display HSK vocabulary grouped by learning state:

- **Mastered** — well-established characters reviewed many times
- **Learning** — characters seen but not yet reliably recalled
- **Struggling** — characters with a high lapse rate
- **Not started** — characters in the HSK list not yet studied

## Requirements

- Ruby 4.0.10 (see `.ruby-version`)
- SQLite3
- An Anki collection export (`.colpkg` file) or a data export from production: optional, for your own learning history

## Setup

[docs/local-development.md](docs/local-development.md) covers the full setup:
reference data, the local sign-in, and bringing in your own learning history.
In short:

```bash
bin/bootstrap          # gems, database, local admin user and reference data
bin/oidc_stub          # local OIDC provider; leave running (install: bin/oidc_stub_setup)
bin/dev                # app and Tailwind watcher on http://localhost:3000
```

Sign in as `test-user` with the password `test-password`.

### Audit unresolved HSK 3.0 gaps

To report words still absent from both the dictionary and TSV fallback stubs:

```bash
bin/rails tag_import:audit_hsk_3_gaps
```

See `docs/DATA_GAPS.md` for current known counts and context.

### Connect an Anki collection directly

The app can read an Anki collection as a second, read-only database
connection, configured in `config/database.yml`
(`tmp/anki/collection.anki21` in development). The connection is marked
`database_tasks: false` so Rails migration commands cannot overwrite your
collection file. To copy its history into the app, see
[Import from Anki](docs/local-development.md#import-from-anki).

## Running the tests

```bash
bundle exec rspec
```

The test suite uses a self-contained Anki test database built from in-memory seed data — no real Anki file is required.

## Architecture

The app uses two SQLite databases simultaneously:

| Connection | Purpose                                             | File                          |
| ---------- | --------------------------------------------------- | ----------------------------- |
| `primary`  | Main app data (dictionary, users, learning records) | `storage/development.sqlite3` |
| `anki`     | Read-only connection to an Anki collection          | `tmp/anki/collection.anki21`  |

### Data model

- **DictionaryEntry** — a single Chinese character or phrase. Has many `Meaning`s and `Tag`s.
- **Meaning** — an English translation with pinyin and a `Source` (e.g. CC-CEDICT or learn_hanzi).
- **Tag** — hierarchical (self-referential). Used to organise vocab by HSK level and lesson.
- **UserLearning** — join between a `User` and a `DictionaryEntry`, with state (`new`, `learning`, `mastered`, `suspended`) migrated from Anki card queue values.
- **ReviewLog** — individual review events migrated from Anki, linked to a `UserLearning`.

### Anki models

`Anki::DB` is an abstract ActiveRecord base that connects to the Anki SQLite. `Anki::Note`, `Anki::Card`, and `Anki::Revlog` are read-only models on top of it. `ReadOnlyRecord` (`app/models/read_only_record.rb`) raises on any write attempt.

## Linting and security

```bash
bin/rubocop              # lint
bin/brakeman --no-pager  # security scan
```

## Deployment

Production runs as a Docker container on a Synology NAS via Portainer.

Pushing to `main` triggers a GitHub Actions pipeline that builds a Docker image, pushes it to a private registry at `gismo:5000` (Tailscale-accessible), and redeploys the Portainer stack automatically.

The compose stack definition and deployment tooling live in the companion [`composer`](../composer) project (`stacks/learn-hanzi/docker-compose.yml`). To redeploy manually:

```bash
cd ../composer
rake provision:learn_hanzi
```

## Contributing

Issues and pull requests welcome. See `CLAUDE.md` for development conventions (commit format, branching, TDD workflow) and `docs/DEVELOPMENT.md` for the project's early development history.
