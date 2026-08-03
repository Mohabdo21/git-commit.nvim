vim.api.nvim_create_user_command("GitCommit", function()
	require("git-commit").commit("all")
end, { desc = "Stage all and commit with AI message", nargs = 0 })

vim.api.nvim_create_user_command("GitCommitStaged", function()
	require("git-commit").commit("staged")
end, { desc = "Commit staged changes with AI message", nargs = 0 })

vim.api.nvim_create_user_command("GitCommitSelect", function()
	require("git-commit").commit("select")
end, { desc = "Select files to stage, then commit with AI message", nargs = 0 })

if vim.g.git_commit_no_default_keymaps ~= true then
	local maps = {
		["<leader>gc"] = { "all", "Git commit: stage all + AI message" },
		["<leader>gC"] = { "staged", "Git commit: staged changes + AI message" },
		["<leader>gs"] = { "select", "Git commit: select files to stage" },
	}
	for lhs, spec in pairs(maps) do
		vim.keymap.set("n", lhs, function()
			require("git-commit").commit(spec[1])
		end, { desc = spec[2] })
	end
end
