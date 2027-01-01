# Local development

This guide gets learn_hanzi running on your machine with real reference data
and a working sign-in, so you can use the app in a browser while you change
it. Setup takes about 10 minutes, most of it downloading dictionaries.

You end up with:

- the development database holding the dictionaries, HSK tags, audio,
  frequency ranks, radicals and stroke order that production uses
- a local OIDC provider that signs you in as an admin, with no external
  account needed
- optionally, your own learning history, restored from production or
  imported from Anki

## Before you start

You need:

- Ruby and the system libraries from `devenv.nix`. With [devenv] and
  [direnv], entering the repository loads them
- about 1 GB of free disk space for downloads in `tmp/`
- `curl` and `sha256sum`, to install the OIDC stub

## 1. Load the reference data

```bash
bin/bootstrap
```

This installs gems, prepares the database, creates the local admin user and
runs every provisioning task in the same order as **Admin > Provision all**.
It downloads several hundred MB the first time.

It is safe to run again. An existing database is migrated, not replaced, and
each provisioning task is idempotent. To provision without the other steps,
run `bin/rails provision:all`.

If a task fails, bootstrap stops there, because later tasks read what earlier
ones import. Fix the cause and run it again.

## 2. Start the OIDC stub

The app signs in only through OpenID Connect. Locally, it uses the same
[Imposter] stub as the real-OIDC test tier, described in
[the stub's documentation](testing/real_oidc_stub.md).

Install the stub once. The script checks the download against the release's
published checksums:

```bash
IMPOSTER_INSTALL_DIR="$HOME/.local/bin" bin/oidc_stub_setup
```

Without `IMPOSTER_INSTALL_DIR`, it installs to `/usr/local/bin` using
`sudo`. On NixOS, `/usr/local/bin` is not on `PATH`, so use a directory that
is, such as `~/.local/bin`.

Then start it, and leave it running in its own terminal:

```bash
bin/oidc_stub
```

It listens on `http://localhost:8080/oidc`, which is the development default
for `OIDC_ISSUER`, so the app needs no configuration to use it.

## 3. Start the app and sign in

```bash
bin/dev
```

Go to `http://localhost:3000`, choose **Sign in with PocketID** and sign in
with:

- username: `test-user`
- password: `test-password`

This is the stub's only user, `oidc-stub@learn-hanzi.test`. `bin/bootstrap`
seeds it as an admin, so the admin pages work too.

To sign in with your real PocketID instead, register a client with the
callback URL `http://localhost:3000/auth/oidc/callback` and set
`OIDC_ISSUER`, `OIDC_CLIENT_ID`, `OIDC_CLIENT_SECRET` and
`OIDC_REDIRECT_URI` before starting the app.

## 4. Bring in your learning history (optional)

Without this step you have an empty account, with every word unstarted.
Load the reference data first: both routes match cards to dictionary entries
by their text.

### Restore from production

1. In production, go to **Settings** and choose **Export data**. This
   downloads `learn_hanzi_export_<date>.json`.
2. Locally, signed in as the stub user, go to **Settings** and restore the
   file, or go straight to `http://localhost:3000/data_imports/new`.

The export contains only your own learning records. They are restored onto
whoever is signed in.

### Import from Anki

1. In Anki, choose **File > Export**, then **Anki Collection Package**.
2. Extract the collection database from the package:

   ```bash
   unzip -o your_collection.colpkg collection.anki21 -d tmp/anki/
   ```

3. Either upload `tmp/anki/collection.anki21` at **Import** in the app, or
   migrate it from the command line for the stub user:

   ```bash
   bin/rails "anki:migrate_to_models[oidc-stub@learn-hanzi.test]"
   ```

Both read the deck named `Mandarin: Vocabulary::a. HSK`.

## Checking pages in a browser

Automated browser checks, such as a Playwright or Selenium session run by an
agent, can sign in the same way: fill `username` and `password` on the
stub's page and submit. No step needs a person.

The sign-in callback must be a URL registered with the stub:

- `http://localhost:3000/auth/oidc/callback` for `bin/dev`
- `http://localhost:31337/auth/oidc/callback`, which the real-OIDC test tier
  uses

To run a second server alongside one on port 3000, use port 31337 and set
the callback to match:

```bash
OIDC_REDIRECT_URI=http://localhost:31337/auth/oidc/callback \
  bin/rails server -p 31337 -P tmp/pids/server-31337.pid
```

## Starting again

```bash
bin/teardown
bin/bootstrap
```

`bin/teardown` deletes the development database and the downloaded data.
It keeps `tmp/anki/`, which holds your own Anki collection.

## Troubleshooting

**`bin/rails db:prepare` fails with `no such column: "pinyin"`.** The
database file exists but has no tables. A server started before the first
bootstrap creates one. `db:prepare` then replays every migration, and the
early ones no longer run cleanly. Run `bin/bootstrap`, which loads
`db/schema.rb` into an empty database, or `bin/rails db:schema:load`.

**Sign-in fails with `SSL_connect ... wrong version number`.** The app tried
to reach the stub over HTTPS. In development, HTTP is allowed only for an
issuer on `localhost` or `127.0.0.1`. Check `OIDC_ISSUER`, and restart any
server that was already running before you changed it.

**The stub shows an error about the redirect URI.** The callback is not one
of the registered URLs listed in
[Checking pages in a browser](#checking-pages-in-a-browser). Add new ones to
`spec/support/imposter/config/imposter-config.yaml`.

[devenv]: https://devenv.sh
[direnv]: https://direnv.net
[Imposter]: https://www.imposter.sh
