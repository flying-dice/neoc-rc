--!strict
-- The JSON decoders rc can be built with. Neither asks which runtime it runs on: the entry point chooses
-- (init.luau: @std/json; simd.luau: simd_json). Both decoders' null sentinels become nil, so a config value set to
-- null simply isn't there.

export type Decoder = {
	name: string,
	decode: (text: string) -> any,
}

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

--- Lute's @std/json, the same pure-Luau module on Lute and on neoc.
local function std(): Decoder
	local lib = require("@std/json")
	return {
		name = "@std/json",
		decode = function(text: string): any
			return dropNulls(lib.deserialize(text), lib.null)
		end,
	}
end

--- simd_json (github.com/flying-dice/neoc-vnd-simd-json), given the loaded module.
local function simd(lib: any): Decoder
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

return { std = std, simd = simd }
