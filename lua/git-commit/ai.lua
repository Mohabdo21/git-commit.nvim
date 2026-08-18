local M = {}

---Check whether the active AI provider is available.
---@param provider_name string
---@param provider_opts any
---@return boolean
M.executable = function(provider_name, provider_opts)
	local providers = require("git-commit.providers")
	local provider = providers[provider_name]
	if not provider then
		return false
	end
	if provider_name == "fabric" then
		return provider.executable(provider_opts.cmd or "")
	end
	return provider.executable()
end

---Generate a commit message via the active provider.
---@param context string
---@param provider_name string
---@param provider_opts any
---@param cb fun(result: any)
M.generate = function(context, provider_name, provider_opts, cb)
	local providers = require("git-commit.providers")
	local provider = providers[provider_name]
	if not provider then
		cb({ code = 1, stderr = "Unknown provider: " .. provider_name })
		return
	end
	provider.generate(context, provider_opts, cb)
end

---Extract a human-readable message from AI command stderr. Providers embed
---JSON errors (e.g. `{"code":502,"message":"Upstream error..."}`); fall back
---to the trimmed raw stderr when there is no parseable payload.
---@param stderr string
---@return string
M.extract_error = function(stderr)
	stderr = (stderr or ""):gsub("%s+$", "")
	local json_start, json_end = stderr:find("{.*}")
	if json_start then
		local prefix = stderr:sub(1, json_start - 1):gsub("[:%s]+$", "")
		local ok, decoded = pcall(vim.json.decode, stderr:sub(json_start, json_end))
		if ok and type(decoded) == "table" and type(decoded.message) == "string" then
			local clean = decoded.message:gsub("%s+$", "")
			if prefix ~= "" then
				return prefix .. ": " .. clean
			end
			return clean
		end
	end
	return stderr
end

return M
