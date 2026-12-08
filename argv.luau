--!strict
-- The arguments after the script, read the way minimist reads them for npm's rc:
--   --key=value  --key value  --flag  --no-flag  -abc (each a flag)  -k value  --a.b=1 (nested)  --  positional
-- Numbers are numbers, "true" and "false" are booleans, a repeated key becomes an array, and the rest go in `_`.

local function coerce(value: string): any
	if value == "true" then
		return true
	elseif value == "false" then
		return false
	end
	local n = tonumber(value)
	if n ~= nil and string.match(value, "^%-?%d") then
		return n
	end
	return value
end

local function set(out: { [string]: any }, key: string, value: any)
	local t = out
	local parts = string.split(key, ".")
	for i = 1, #parts - 1 do
		local nextT = t[parts[i]]
		if type(nextT) ~= "table" then
			nextT = {}
			t[parts[i]] = nextT
		end
		t = nextT
	end
	local last = parts[#parts]
	local existing = t[last]
	if existing == nil then
		t[last] = value
	elseif type(existing) == "table" and existing[1] ~= nil then
		table.insert(existing, value)
	else
		t[last] = { existing, value }
	end
end

local function parse(args: { string }): { [string]: any }
	local out: { [string]: any } = { _ = {} }
	local i = 1
	while i <= #args do
		local arg = args[i]
		if arg == "--" then
			for j = i + 1, #args do
				table.insert(out._, coerce(args[j]))
			end
			break
		end
		local key, value = string.match(arg, "^%-%-([^=]+)=(.*)$")
		if key then
			set(out, key, coerce(value))
		elseif string.match(arg, "^%-%-no%-.+") then
			set(out, string.sub(arg, 6), false)
		elseif string.match(arg, "^%-%-.+") then
			local name = string.sub(arg, 3)
			local nextArg = args[i + 1]
			if nextArg ~= nil and not string.match(nextArg, "^%-") then
				set(out, name, coerce(nextArg))
				i += 1
			else
				set(out, name, true)
			end
		elseif string.match(arg, "^%-[^%-]") then
			local letters = string.sub(arg, 2)
			for j = 1, #letters - 1 do
				set(out, string.sub(letters, j, j), true)
			end
			local last = string.sub(letters, -1)
			local nextArg = args[i + 1]
			if nextArg ~= nil and not string.match(nextArg, "^%-") then
				set(out, last, coerce(nextArg))
				i += 1
			else
				set(out, last, true)
			end
		else
			table.insert(out._, coerce(arg))
		end
		i += 1
	end
	return out
end

return { parse = parse }
