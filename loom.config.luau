-- rc as a package. Lute's Loom reads `package`. simd_json is used only on neoc (rc's JSON there); on Lute, rc reads
-- JSON with @std/json and never requires it.
return {
	package = {
		name = "rc",
		version = "0.1.0",
		dependencies = {
			simd_json = {
				rev = "v0.1.0",
				source = "https://github.com/flying-dice/neoc-vnd-simd-json",
				sourceKind = "github",
			},
		},
	},
}
