local M = {}

--- Run a git command asynchronously. cb receives the vim.system result object.
---@param args string[]
---@param cb fun(result: any)
M.run = function(args, cb)
	vim.system(args, { text = true }, cb)
end

---@param staged boolean
---@param excludes string[]
---@return string[]
M.diff_args = function(staged, excludes)
	local args = { "git", "diff", "--no-color" }
	if staged then
		args[#args + 1] = "--cached"
	end
	args[#args + 1] = "--"
	for _, ex in ipairs(excludes) do
		args[#args + 1] = ex
	end
	return args
end

---@param message string
---@return string[]
M.commit_args = function(message)
	return { "git", "commit", "-m", message }
end

---@param files string[]
---@return string[]
M.stage_args = function(files)
	local args = { "git", "add", "--" }
	for _, f in ipairs(files) do
		args[#args + 1] = f
	end
	return args
end

---Check whether cwd is inside a git work tree.
---@return boolean
M.in_repo = function()
	local out = vim.fn.system({ "git", "rev-parse", "--is-inside-work-tree" })
	return vim.v.shell_error == 0 and out:match("^true") ~= nil
end

---Async check whether the index contains staged changes.
---@param cb fun(has_staged: boolean)
M.has_staged = function(cb)
	vim.system({ "git", "diff", "--cached", "--quiet" }, function(result)
		cb(result.code == 1)
	end)
end

---List unstaged and untracked files from `git status --porcelain`.
---Each entry is { path = string, status = string } where status is the
---worktree column (e.g. "M", "?", "D").
---@return { path: string, status: string }[]
M.unstaged = function()
	local out = vim.fn.system({ "git", "status", "--porcelain" })
	if vim.v.shell_error ~= 0 then
		return {}
	end
	local files = {}
	for line in vim.gsplit(out, "\n", { plain = true }) do
		if line ~= "" then
			local index_col = line:sub(1, 1)
			if index_col == " " or index_col == "?" then
				files[#files + 1] = { path = line:sub(4), status = line:sub(2, 2) }
			end
		end
	end
	return files
end

---@param files string[]
---@param cb fun(result: any)
M.stage = function(files, cb)
	M.run(M.stage_args(files), cb)
end

M.stage_all = function(cb)
	M.run({ "git", "add", "-A" }, cb)
end

---@param staged boolean
---@param excludes string[]
---@param cb fun(result: any)
M.diff = function(staged, excludes, cb)
	M.run(M.diff_args(staged, excludes), cb)
end

---Async status summary for AI context.
---@param cb fun(result: any)
M.status = function(cb)
	M.run({ "git", "status" }, cb)
end

---@param message string
---@param cb fun(result: any)
M.commit = function(message, cb)
	M.run(M.commit_args(message), cb)
end

return M
