# neoc-rc

`rc` for Luau: an app's configuration from defaults, config files, environment variables and command-line arguments, merged the way
Node's [`rc`](https://www.npmjs.com/package/rc) does it. One package for [Lute](https://github.com/luau-lang/lute) and
[neoc](https://github.com/flying-dice/neoc): JSON config is read with Lute's own `@std/json` on Lute, and with
[simd_json](https://github.com/flying-dice/neoc-vnd-simd-json) on neoc.

```luau
local rc = require("@rc")

local conf = rc("myapp", {
	port = 8080,
	db = { host = "localhost" },
})
print(conf.port, conf.db.host)
```

## Where configuration comes from

Later sources win. Tables merge key by key; arrays and everything else are replaced.

1. The defaults you pass (a table, or INI text).
2. `/etc/myapp/config`, `/etc/myapprc`
3. `~/.config/myapp/config`, `~/.config/myapp`, `~/.myapp/config`, `~/.myapprc`
4. `.myapprc` in the working directory or the nearest folder above it
5. The file named by `$myapp_config`, then the file named by `--config`
6. Environment variables starting with `myapp_` (any case). `__` nests: `myapp_db__host=x` gives `{ db = { host = "x" } }`.
7. The arguments after the script, read as minimist reads them: `--port=9000`, `--db.host x`, `--verbose`,
   `--no-color`, `-abc`, and everything else in `_`.

When any file was read, `conf.configs` lists them in order and `conf.config` is the last.

A file is JSON when it starts with `{` (`//` and `/* */` comments allowed) and INI otherwise: `key = value`,
`[section]` and `[a.b]` for nested tables, `key[] = value` for arrays, `;` and `#` comments. As in npm's `rc`, INI and
environment values are text; arguments that look like numbers are numbers. A JSON `null` leaves the key unset.

## API

- `rc(name, defaults?, argv?, parse?, options?)`: the merged table. `argv` replaces the parsed arguments (a table, as
  minimist would give); `parse` replaces the file parser; `options` overrides `env`, `cwd`, `home` and `etc` (for tests).
- `rc.parse(text)`: parse one config file's text, JSON or INI.
- `rc.jsonDecoder()`: `"simd_json"` on neoc, `"@std/json"` on Lute.

## Installing

rc is a package: [`loom.config.luau`](loom.config.luau) names it and its one dependency, simd_json, which only neoc
uses. Add it to your project's `loom.config.luau`:

```luau
rc = { rev = "v0.1.0", source = "https://github.com/flying-dice/neoc-rc", sourceKind = "github" },
```

**On Lute**, `lute pkg install`, then alias `rc` to the installed folder in your `.luaurc`. Lute grants nothing, so
nothing else is needed.

**On neoc**, rc also needs simd_json's native library for your machine, aliased as `simd_json`, and these grants:
`--allow simd_json,@lute/fs,@lute/process,@lute/system` (files, environment and paths come from Lute's `@std` library,
which neoc runs unchanged). How neoc links native packages for development and builds them into an app for each target
is [neoc's decision 041](https://github.com/flying-dice/neoc/blob/main/crates/neoc/requirements/decisions/041-an-app-ships-as-one-ntar-per-target.md);
[`tests/run.sh`](tests/run.sh) shows the hand-wired version.

## How rc tells the runtimes apart

neoc keeps Lua 5.1's `package` table and Lute does not, so rc uses simd_json when `package` is there. On neoc, if
simd_json can't be loaded, rc says so rather than falling back.

## Develop

```sh
tests/run.sh    # the tests on Lute, then on neoc (LUTE=..., NEOC=... to pick the binaries)
```

The tests run unchanged on both and read only files they write under `tests/.tmp`. CI runs them on Linux x86-64, Linux
arm64 and macOS arm64, with Lute v1.0.0 and neoc v0.3.0. The root `.luaurc` holds the aliases for developing here
only (`rc`, `rc_argv`, and `simd_json` pointing at `.deps/`).

## Licence

MIT.
