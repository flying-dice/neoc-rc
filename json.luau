--!strict
-- JSON for rc, from the runtime's own ecosystem: simd_json on neoc, Lute's @std/json on Lute.
--
-- neoc is told apart by its Lua 5.1 `package` table, which Lute does not have. Both decoders' null sentinels become
-- nil, so a config value set to null simply isn't there.

export type Decoder = {
	name: string,
	decode: (text: string) -> any,
}

local function isNeoc(): boolean
	return rawget(_G, "package") ~= nil
end

local function dropNulls(value: any, null: any): any
	if value == null then
		return nil
	end
	if type(value) == "table" then
		local out = {}
		for k, v in value do
			out[k] = dropNulls(v, null)
		end
		return out
	end
	return value
end

local function simd(): Decoder
	-- rc's loom.config.luau names simd_json as a dependency under this alias. Under neoc it is granted by its library
	-- name: --allow simd_json.
	local ok, lib = pcall(require, "@simd_json")
	if not ok then
		error(
			`rc: on neoc, rc reads JSON with simd_json, which could not be loaded ({lib}). Install rc's dependencies, `
				.. "link them, and allow simd_json.",
			0
		)
	end
	return {
		name = "simd_json",
		decode = function(text: string): any
			local value, err = lib.decode(text)
			if value == nil and err ~= nil then
				error(err.message or tostring(err), 0)
			end
			return dropNulls(value, lib.null)
		end,
	}
end

local function std(): Decoder
	local lib = require("@std/json")
	return {
		name = "@std/json",
		decode = function(text: string): any
			return dropNulls(lib.deserialize(text), lib.null)
		end,
	}
end

local chosen: Decoder? = nil

return {
	isNeoc = isNeoc,
	--- The decoder for this runtime, chosen once.
	get = function(): Decoder
		if chosen == nil then
			chosen = if isNeoc() then simd() else std()
		end
		return chosen :: Decoder
	end,
}
