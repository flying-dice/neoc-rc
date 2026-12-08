--!strict
-- rc's tests. They run unchanged on Lute and on neoc (tests/run.sh runs both) and need nothing outside this folder.
-- The argument picks the entry point under test: `std` (require("@rc"), the default) or `simd` (require("@rc/simd")).

local process = require("@lute/process")
local entry = process.args[2] or "std"
assert(entry == "std" or entry == "simd", `unknown entry {entry}: std or simd`)
local rc = if entry == "simd" then require("@rc/simd") else require("@rc")
local fs = require("@std/fs")
local path = require("@std/path")
local stdprocess = require("@std/process")

local passed, failed = 0, 0
local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
		print(`PASS {name}`)
	else
		failed += 1
		print(`FAIL {name}: {err}`)
	end
end
local function eq(actual: any, expected: any, what: string)
	if actual ~= expected then
		error(`{what}: expected {tostring(expected)}, got {tostring(actual)}`, 2)
	end
end

local root = path.format(path.join(stdprocess.cwd(), "tests", ".tmp"))
if fs.exists(root) then
	fs.removeDirectory(root, { recursive = true })
end
local function write(rel: string, text: string): string
	local p = path.format(path.join(root, rel))
	fs.createDirectory(path.format(path.dirname(p)), { makeParents = true })
	fs.writeStringToFile(p, text)
	return p
end

-- /etc, a home folder and a project with a nested working directory, all under tests/.tmp
write("etc/myapp/config", "port = 1\nname = from-etc\n")
write("etc/myapprc", "port = 2\n")
write("home/.config/myapp/config", "port = 3\n")
write("home/.myapp/config", "port = 4\n")
write(
	"home/.myapprc",
	[[{
	// JSON with comments, as rc allows
	"port": 5, /* still five */
	"db": { "host": "home-db", "user": "admin" },
	"tags": ["a", "b"],
	"gone": null
}]]
)
write("project/.myapprc", "[db]\nhost = project-db\n[db.pool]\nsize = 10\n[features]\nlist[] = one\nlist[] = two\nquoted = \"true\"\n")
write("project/sub/keep", "")
local envFile = write("extra/from-env.json", '{ "port": 7, "via": "env-file" }')
local argFile = write("extra/from-arg", "port = 8\nvia = arg-file\n")

local opts = {
	etc = path.format(path.join(root, "etc")),
	home = path.format(path.join(root, "home")),
	cwd = path.format(path.join(root, "project", "sub")),
	env = { HOME = "/ignored", MYAPP_db__password = "s3cret", myapp_mode = "dev", OTHER_port = "99" },
}

test("defaults come first and stand when nothing overrides them", function()
	local conf = rc("myapp", { timeout = 30, port = 0 }, { _ = {} }, nil, opts)
	eq(conf.timeout, 30, "timeout")
end)

test("files merge in rc's order: /etc, home, then the nearest .myapprc above the working directory", function()
	local conf = rc("myapp", {}, { _ = {} }, nil, opts)
	eq(conf.port, 5, "port (home .myapprc beats /etc and ~/.config)")
	eq(conf.name, "from-etc", "name kept from /etc/myapp/config")
	eq(conf.db.host, "project-db", "db.host from the project's .myapprc")
	eq(conf.db.user, "admin", "db.user kept from home: tables merge")
	eq(conf.db.pool.size, "10", "INI values are text, nested sections nest")
	eq(conf.features.list[2], "two", "INI key[] makes an array")
	eq(conf.features.quoted, "true", "a quoted INI value stays text")
	eq(conf.gone, nil, "a JSON null is no value")
	eq(conf.tags[1], "a", "JSON arrays")
	eq(#conf.configs, 6, "configs lists each file read")
	eq(conf.config, path.format(path.join(root, "project", ".myapprc")), "config is the last file read")
end)

test("environment variables: case-insensitive prefix, __ nests, other prefixes ignored", function()
	local conf = rc("myapp", {}, { _ = {} }, nil, opts)
	eq(conf.db.password, "s3cret", "MYAPP_db__password")
	eq(conf.mode, "dev", "myapp_mode")
	eq(conf.port, 5, "OTHER_port ignored")
end)

test("$myapp_config and --config add a file each, the --config one last", function()
	local env = table.clone(opts.env :: { [string]: string })
	env.myapp_config = envFile
	local conf = rc("myapp", {}, { _ = {}, config = argFile }, nil, {
		etc = opts.etc, home = opts.home, cwd = opts.cwd, env = env,
	})
	eq(conf.port, "8", "port from the --config file (INI values are text)")
	eq(conf.via, "arg-file", "via")
	eq(conf.config, argFile, "config")
end)

test("arguments win over everything", function()
	local conf = rc("myapp", {}, { _ = {}, port = 9000, db = { host = "cli" } }, nil, opts)
	eq(conf.port, 9000, "port")
	eq(conf.db.host, "cli", "db.host")
	eq(conf.db.user, "admin", "db.user still merged")
end)

test("defaults may be INI text", function()
	local conf = rc("nothing-here", "retries = 3\n[log]\nlevel = info\n", { _ = {} }, nil, opts)
	eq(conf.retries, "3", "retries")
	eq(conf.log.level, "info", "log.level")
	eq(conf.configs, nil, "no files read: no configs")
end)

test("arguments are read the way minimist reads them", function()
	local argv = require("@rc_argv")
	local a = argv.parse({ "--port=9000", "--db.host", "x", "--verbose", "--no-color", "-ab", "-n", "5", "rest", "--", "--raw" })
	eq(a.port, 9000, "--port=9000 is a number")
	eq(a.db.host, "x", "--db.host x nests")
	eq(a.verbose, true, "--verbose")
	eq(a.color, false, "--no-color")
	eq(a.a, true, "-ab: a")
	eq(a.b, true, "-ab: b")
	eq(a.n, 5, "-n 5")
	eq(a._[1], "rest", "positional")
	eq(a._[2], "--raw", "after --, everything is positional")
end)

test("each entry point reads JSON with its own decoder: @rc with @std/json, @rc/simd with simd_json", function()
	eq(rc.jsonDecoder(), if entry == "simd" then "simd_json" else "@std/json", "decoder")
	eq(rc.parse('{ "a": { "b": [1, 2] } }').a.b[2], 2, "parse")
end)

test("a malformed JSON file names the problem", function()
	local ok, err = pcall(rc.parse, "{ not json")
	eq(ok, false, "refused")
	assert(type(err) == "string" and #err > 0, "an error message")
end)

fs.removeDirectory(root, { recursive = true })
print(`{passed} passed, {failed} failed ({rc.jsonDecoder()})`)
if failed > 0 then
	error(`{failed} test(s) failed`, 0)
end
