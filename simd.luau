--!strict
-- `require("@rc/simd")`: the same rc, reading JSON with simd_json, a native module. Use it on neoc, which loads native
-- modules; grant it by its library name, simd_json. rc's loom.config.luau names simd_json as a dependency.
local core = require("./core")
local json = require("./json")
return core.make(json.simd(require("@simd_json")))
