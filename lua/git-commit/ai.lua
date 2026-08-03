local M = {}

---Check whether the binary that backs `cmd` exists on PATH.
---@param cmd string The shell command template that generates commit messages.
---@return boolean
M.executable = function(cmd)
	local bin = cmd:match("^%S+")
	return bin ~= nil and vim.fn.executable(bin) == 1
end

---Run the AI command with `diff` piped to its stdin.
---@param diff string
---@param cmd string
---@param cb fun(result: vim.SystemCompleted)
M.generate = function(diff, cmd, cb)
	vim.system({ "sh", "-c", cmd }, { stdin = diff, text = true }, cb)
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
