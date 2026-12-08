--!strict
-- rc: an app's configuration from defaults, config files, environment variables and command-line arguments, merged
-- in that order, the way Node's `rc` package does it. Runs on Lute and on neoc.
--
--   local rc = require("@rc")
--   local conf = rc("myapp", { port = 8080 })
--
-- Later sources win; tables merge, arrays are replaced:
--   1. defaults
--   2. /etc/myapp/config, /etc/myapprc
--   3. ~/.config/myapp/config, ~/.config/myapp, ~/.myapp/config, ~/.myapprc
--   4. .myapprc in the working directory or the nearest folder above it
--   5. the file named by $myapp_config, then the file named by --config
--   6. environment variables starting with myapp_ (case-insensitive); __ nests: myapp_db__host=x is { db = { host = "x" } }
--   7. the arguments after the script: --port=9000, --db.host=x, --flag, --no-flag
-- `configs` lists the files read and `config` is the last of them, when any were.
--
-- A file is JSON when it starts with `{` (comments allowed) and INI otherwise. JSON is read with simd_json on neoc
-- and with @std/json on Lute.

local argvlib = require("@self/argv")
local inilib = require("@self/ini")
local jsonlib = require("@self/json")
local fs = require("@std/fs")
local path = require("@std/path")
local stdprocess = require("@std/process")
local process = require("@lute/process")

export type Options = {
	--- Environment variables (default: the process's).
	env: { [string]: string }?,
	--- Where to start looking for .<name>rc (default: the working directory).
	cwd: string?,
	--- The home folder (default: the user's).
	home: string?,
	--- The system configuration folder (default: /etc).
	etc: string?,
}

type Config = { [string]: any }

--- Removes `//` and `/* */` comments outside strings, as npm's strip-json-comments does for rc.
local function stripJsonComments(text: string): string
	local out, i, n = {}, 1, #text
	local inString = false
	while i <= n do
		local c = string.sub(text, i, i)
		if inString then
			table.insert(out, c)
			if c == "\\" then
				table.insert(out, string.sub(text, i + 1, i + 1))
				i += 1
			elseif c == '"' then
				inString = false
			end
		elseif c == '"' then
			inString = true
			table.insert(out, c)
		elseif string.sub(text, i, i + 1) == "//" then
			local nl = string.find(text, "\n", i, true)
			i = (nl or n + 1) - 1
		elseif string.sub(text, i, i + 1) == "/*" then
			local close = string.find(text, "*/", i + 2, true)
			i = (close or n) + 1
		else
			table.insert(out, c)
		end
		i += 1
	end
	return table.concat(out)
end

--- A config file's contents as a table: JSON when it starts with `{`, INI otherwise.
local function parse(content: string): Config
	if string.match(content, "^%s*{") then
		return jsonlib.get().decode(stripJsonComments(content))
	end
	return inilib.parse(content)
end

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in value do
		out[k] = copy(v)
	end
	return out
end

local function isArray(t: any): boolean
	return type(t) == "table" and (t[1] ~= nil or next(t) == nil)
end

--- deep-extend: tables merge key by key, arrays and everything else are replaced by a copy.
local function merge(into: Config, from: Config?)
	if from == nil then
		return
	end
	for k, v in from do
		local existing = into[k]
		if type(v) == "table" and not isArray(v) and type(existing) == "table" and not isArray(existing) then
			merge(existing, v)
		else
			into[k] = copy(v)
		end
	end
end

--- Environment variables starting with `prefix` (case-insensitive), `__` nesting.
local function fromEnv(prefix: string, env: { [string]: string }): Config
	local out: Config = {}
	local lower = string.lower(prefix)
	for key, value in env do
		if string.sub(string.lower(key), 1, #lower) == lower then
			local parts = {}
			for _, part in string.split(string.sub(key, #prefix + 1), "__") do
				if part ~= "" then
					table.insert(parts, part)
				end
			end
			if #parts > 0 then
				local t = out
				for i = 1, #parts - 1 do
					local nextT = t[parts[i]]
					if type(nextT) ~= "table" then
						nextT = {}
						t[parts[i]] = nextT
					end
					t = nextT
				end
				t[parts[#parts]] = value
			end
		end
	end
	return out
end

local function isFile(p: string): boolean
	return fs.exists(p) and fs.type(p) == "file"
end

--- The nearest `.<name>rc` at or above `from`.
local function find(file: string, from: string): string?
	local dir = from
	while true do
		local candidate = path.format(path.join(dir, file))
		if isFile(candidate) then
			return candidate
		end
		local parent = path.format(path.dirname(dir))
		if parent == dir or parent == "" then
			return nil
		end
		dir = parent
	end
end

local function rc(name: string, defaults: (Config | string)?, argv: Config?, parser: ((string) -> Config)?, options: Options?): Config
	assert(type(name) == "string" and name ~= "", "rc: the app's name is required")
	local opts: Options = options or {}
	local read = parser or parse
	local env = opts.env or process.env
	local cwd = opts.cwd or path.format(stdprocess.cwd())
	local home = opts.home or path.format(stdprocess.homedir())
	local etc = opts.etc or "/etc"
	local args = argv or argvlib.parse({ table.unpack(process.args, 2) })

	local base: Config = if type(defaults) == "string" then read(defaults) else copy(defaults or {})
	local configs: { Config } = { base }
	local files: { string } = {}
	local seen: { [string]: boolean } = {}

	local function add(file: string?)
		if file == nil or file == "" or seen[file] or not isFile(file) then
			return
		end
		seen[file] = true
		table.insert(configs, read(fs.readFileToString(file)))
		table.insert(files, file)
	end

	add(path.format(path.join(etc, name, "config")))
	add(path.format(path.join(etc, name .. "rc")))
	add(path.format(path.join(home, ".config", name, "config")))
	add(path.format(path.join(home, ".config", name)))
	add(path.format(path.join(home, "." .. name, "config")))
	add(path.format(path.join(home, "." .. name .. "rc")))
	add(find("." .. name .. "rc", cwd))
	local envConf = fromEnv(name .. "_", env)
	add(envConf.config)
	add(args.config)

	local result: Config = {}
	for _, c in configs do
		merge(result, c)
	end
	merge(result, envConf)
	merge(result, args)
	if #files > 0 then
		result.configs = files
		result.config = files[#files]
	end
	return result
end

local module = {
	parse = parse,
	--- The JSON decoder this runtime uses: "simd_json" on neoc, "@std/json" on Lute.
	jsonDecoder = function(): string
		return jsonlib.get().name
	end,
}

return setmetatable(module, {
	__call = function(_, ...)
		return rc(...)
	end,
}) :: typeof(module) & ((
	name: string,
	defaults: (Config | string)?,
	argv: Config?,
	parser: ((string) -> Config)?,
	options: Options?
) -> Config)
