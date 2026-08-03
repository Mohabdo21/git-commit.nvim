local M = {}

function M.check()
	vim.health.start("git-commit.nvim")

	local v = vim.version()
	if v.major == 0 and v.minor < 10 then
		vim.health.error(
			"Neovim 0.10+ required",
			"Uses vim.system, vim.health. Found " .. vim.inspect(v)
		)
	else
		vim.health.ok(("Neovim %d.%d.%d"):format(v.major, v.minor, v.patch))
	end

	if vim.fn.executable("git") == 1 then
		vim.health.ok("git found")
	else
		vim.health.error("git not found", "Install git and ensure it is on PATH")
	end

	local gc = require("git-commit")
	local cmd = gc.get_config().ai.cmd
	local bin = cmd:match("^%S+")
	if bin and vim.fn.executable(bin) == 1 then
		vim.health.ok(("AI command found: %s"):format(bin))
	else
		vim.health.error(
			("AI command not found: %s"):format(bin or cmd),
			"Install it, or override with setup({ ai = { cmd = '...' } })"
		)
	end
end

return M
