# neoc-rc

`rc` for Luau: an app's configuration from defaults, config files, environment variables and command-line arguments, merged the way
Node's [`rc`](https://www.npmjs.com/package/rc) does it. One package for [Lute](https://github.com/luau-lang/lute) and
[neoc](https://github.com/flying-dice/neoc), with the same code and the same results on both. `@rc` reads JSON config
with Lute's own `@std/json`; on neoc, `@rc/simd` is the same rc reading it with
[simd_json](https://github.com/flying-dice/neoc-vnd-simd-json).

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
- `rc.jsonDecoder()`: `"@std/json"` for `@rc`, `"simd_json"` for `@rc/simd`.

## Installing

These are manual steps; nothing generates them. Lute's package manager, Loom, fetches the Luau source. You write one
alias line, and for `@rc/simd` you fetch one native library.

**1. Add rc to your project's `loom.config.luau` and install it.**

`v0.1.0` is the first release, and it isn't tagged yet. Until it is, pin a commit of `main` instead, with its full SHA
in place of `v0.1.0` here and in the folder names below. CI installs each commit this way, in a fresh project
(`rev = "<40-character commit SHA>"`, then `./Packages/rc@<that SHA>`).

```luau
return {
	package = {
		name = "myapp",
		version = "0.1.0",
		dependencies = {
			rc = { rev = "v0.1.0", source = "https://github.com/flying-dice/neoc-rc", sourceKind = "github" },
		},
	},
}
```

```sh
lute pkg install    # writes Packages/rc@v0.1.0 (and simd_json's source, which only @rc/simd uses)
```

**2. Alias it in your project's `.luaurc`.** Neither runtime reads Loom's lockfile, so `require("@rc")` needs this line:

```json
{ "aliases": { "rc": "./Packages/rc@v0.1.0" } }
```

Change the folder when you change `rev`. Without an alias, `require("./Packages/rc@v0.1.0")` works too.

**3. Run it.**

```sh
lute run main.luau
neoc run --allow @lute/fs,@lute/process,@lute/system main.luau
```

Lute grants nothing. neoc needs those three grants because rc reads files, the environment and paths through Lute's
`@std` library, which neoc runs unchanged.

### `@rc/simd` on neoc

`@rc/simd` also needs simd_json's native library for your machine. Loom doesn't fetch binaries, so download it once by
following [simd_json's "Get the library"](https://github.com/flying-dice/neoc-vnd-simd-json#get-the-library). That
puts it at `native/simd_json.so` (`.dylib` on macOS). Then alias it next to rc in `.luaurc`:

```json
{ "aliases": { "rc": "./Packages/rc@v0.1.0", "simd_json": "./native/simd_json" } }
```

```sh
neoc run --allow simd_json,@lute/fs,@lute/process,@lute/system main.luau
```

The alias must be called `simd_json`, because that is what `@rc/simd` requires. The grant is the library's file name
(`simd_json`), not the alias. Don't commit `native/`: each machine fetches its own.

## Choosing the JSON reader

rc never asks which runtime it is on. You choose by what you require:

- `require("@rc")` reads JSON with `@std/json`, Lute's pure-Luau library, which neoc runs unchanged. It works the same
  on both.
- `require("@rc/simd")` is the same rc reading JSON with simd_json, a native module. It needs a runtime that loads
  native modules (neoc) and the `simd_json` grant.

## Develop

The root `.luaurc` holds this repository's development aliases: `rc`, `rc_argv`, and `simd_json` pointing at
`.deps/simd_json`. It is left out of the archive Loom installs (`.gitattributes`). Before the first test run, put simd_json's
library at `.deps/simd_json.so` (`.dylib` on macOS) by following
[simd_json's "Get the library"](https://github.com/flying-dice/neoc-vnd-simd-json#get-the-library), with `.deps` in
place of `native`. Then:

```sh
tests/run.sh    # @rc on Lute and on neoc, then @rc/simd on neoc (LUTE=..., NEOC=... to pick the binaries)
```

The tests run unchanged on both and read only files they write under `tests/.tmp`. CI runs them on Linux x86-64, Linux
arm64, macOS arm64 and Windows x86-64 (`@rc` only: neoc has no native modules on Windows), with Lute v1.0.0 and neoc v0.3.0, after fetching the library with the same documented commands.

## Licence

MIT.
