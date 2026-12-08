--!strict
-- INI, as npm's `ini` reads it for rc: `key = value`; `[section]` and `[a.b]` (nested tables); `key[] = value` (an
-- array); `;` and `#` comments; quoted values kept as text; `true`, `false` and `null` read as such; everything else
-- is text, as in npm's ini (rc does not turn "8080" into a number).

local function unquote(value: string): string
	local first, last = string.sub(value, 1, 1), string.sub(value, -1)
	if #value >= 2 and (first == '"' or first == "'") and last == first then
		return string.sub(value, 2, -2)
	end
	-- an unquoted value ends at an inline comment
	local cut = string.find(value, "%s[;#]")
	if cut then
		value = string.sub(value, 1, cut - 1)
	end
	return (string.gsub(value, "%s+$", ""))
end

local function coerce(raw: string): any
	local value = unquote(raw)
	if value ~= raw then
		local first = string.sub(raw, 1, 1)
		if first == '"' or first == "'" then
			return value -- quoted: always text
		end
	end
	if value == "true" then
		return true
	elseif value == "false" then
		return false
	elseif value == "null" then
		return nil
	end
	return value
end

local function sectionTable(root: { [string]: any }, name: string): { [string]: any }
	local t = root
	for part in string.gmatch(name, "[^%.]+") do
		local nextT = t[part]
		if type(nextT) ~= "table" then
			nextT = {}
			t[part] = nextT
		end
		t = nextT
	end
	return t
end

local function parse(text: string): { [string]: any }
	local root: { [string]: any } = {}
	local current = root
	for line in string.gmatch(text .. "\n", "([^\r\n]*)\r?\n") do
		local trimmed = string.match(line, "^%s*(.-)%s*$") :: string
		if trimmed == "" or string.sub(trimmed, 1, 1) == ";" or string.sub(trimmed, 1, 1) == "#" then
			continue
		end
		local section = string.match(trimmed, "^%[(.+)%]$")
		if section then
			current = sectionTable(root, (string.match(section, "^%s*(.-)%s*$") :: string))
			continue
		end
		local key, value = string.match(trimmed, "^([^=]-)%s*=%s*(.*)$")
		if key == nil then
			key, value = trimmed, "true" -- a bare key is true, as in npm's ini
		end
		assert(key and value)
		local arrayKey = string.match(key, "^(.-)%[%]$")
		if arrayKey then
			local list = current[arrayKey]
			if type(list) ~= "table" then
				list = {}
				current[arrayKey] = list
			end
			table.insert(list, coerce(value))
		else
			current[key] = coerce(value)
		end
	end
	return root
end

return { parse = parse }
