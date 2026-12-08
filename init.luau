--!strict
-- `require("@rc")`: rc reading JSON with Lute's @std/json, which Lute and neoc both run. See core.luau.
local core = require("@self/core")
local json = require("@self/json")
return core.make(json.std())
