local git = require("git-commit.git")
local ai = require("git-commit.ai")
local ui = require("git-commit.ui")

local M = {}

---@class git-commit.Opts
---@field excludes string[] Pathspecs excluded from the AI diff
---@field provider "fabric" | "ollama" | "openai" | "anthropic" AI backend
---@field prompt? string | string[] Custom system prompt. String or list of lines joined with newlines (nil = built-in default)
---@field commit_types? { key: string, description: string }[] Commit type options for picker (nil = skip picker)
---@field ai table<string, string> Legacy: { cmd = <shell command> } for fabric
---@field ollama { base_url: string, model: string }
---@field openai { api_key: string, base_url: string, model: string }
---@field anthropic { api_key: string, model: string, max_tokens: integer }
---@field ui { editor_width: integer, spinner_width: integer, spinner_height: integer }

local config = {
	excludes = {
		":^go.sum",
		":^**/uv.lock",
		":^**/bun.lock",
	},
	provider = "fabric",
	prompt = nil,
	commit_types = {
		{ key = "feat", description = "A new feature" },
		{ key = "fix", description = "A bug fix" },
		{ key = "docs", description = "Documentation changes" },
		{ key = "refactor", description = "Code restructuring" },
		{ key = "perf", description = "Performance improvement" },
		{ key = "test", description = "Adding or updating tests" },
		{ key = "chore", description = "Other changes" },
		{ key = "style", description = "Formatting, whitespace" },
		{ key = "ci", description = "CI/CD changes" },
		{ key = "build", description = "Build system changes" },
		{ key = "revert", description = "Revert a commit" },
	},
	ai = { cmd = "fabric -sp summarize_git_diff" },
	ollama = {
		base_url = "http://localhost:11434",
		model = "llama3.1",
	},
	openai = {
		api_key = "",
		base_url = "https://api.openai.com",
		model = "gpt-4o-mini",
	},
	anthropic = {
		api_key = os.getenv("ANTHROPIC_API_KEY") or "",
		model = "claude-sonnet-4-5-20250514",
		max_tokens = 1024,
	},
	ui = { editor_width = 80, spinner_width = 40, spinner_height = 3 },
}

M.get_config = function()
	return config
end

---@param opts? git-commit.Opts
M.setup = function(opts)
	opts = opts or {}
	config = vim.tbl_deep_extend("force", config, opts)
end

---Run fn outside any fast-event context (vim.system callbacks) so blocking
---vim.fn calls and UI APIs are legal.
---@param fn fun()
local function defer(fn)
	vim.schedule(fn)
end

---Build provider-specific options from the current config.
---@return table
local function provider_opts()
	local opts = {}
	if config.provider == "fabric" then
		opts = { cmd = config.ai.cmd }
	elseif config.provider == "ollama" then
		opts = { base_url = config.ollama.base_url, model = config.ollama.model }
	elseif config.provider == "openai" then
		opts = {
			api_key = config.openai.api_key,
			base_url = config.openai.base_url,
			model = config.openai.model,
		}
	elseif config.provider == "anthropic" then
		opts = {
			api_key = config.anthropic.api_key,
			model = config.anthropic.model,
			max_tokens = config.anthropic.max_tokens,
		}
	else
		vim.notify("Unknown provider: " .. tostring(config.provider) .. ". Check setup().", vim.log.levels.ERROR)
	end
	if config.prompt then
		if type(config.prompt) == "table" then
			opts.system_prompt = table.concat(config.prompt, "\n")
		else
			opts.system_prompt = config.prompt
		end
	end
	return opts
end

---Generate a commit message for `context` (git status + diff), offering
---recovery when the AI command fails (e.g. an upstream provider outage):
---retry, or write the message by hand.
local generate

---Commit the user's final message.
local commit_message

---Commit the currently staged diff with an AI-generated message.
---Runs only against the index; never stages.
local function commit_staged()
	git.has_staged(function(has_staged)
		defer(function()
			if not has_staged then
				vim.notify("No staged changes to commit", vim.log.levels.WARN)
				return
			end
			if not ai.executable(config.provider, provider_opts()) then
				vim.notify(
					string.format("%s provider unavailable. Check `:checkhealth git-commit`.", config.provider),
					vim.log.levels.ERROR
				)
				return
			end

			local loading_win, stop_spinner = ui.show_loading("Generating commit message...", config.ui)
			local function done_loading()
				stop_spinner()
				pcall(vim.api.nvim_win_close, loading_win, true)
			end
			local status, diff
			local pending = 2
			local function done()
				pending = pending - 1
				if pending ~= 0 then
					return
				end
				defer(function()
					if diff.code ~= 0 then
						done_loading()
						vim.notify("git diff failed: " .. (diff.stderr or ""), vim.log.levels.ERROR)
						return
					end
					local status_text = status.code == 0 and (status.stdout or "") or ""
					local context = (status_text .. "\n\n" .. (diff.stdout or "")):gsub("^\n+", "")
					if config.commit_types then
						ui.select_commit_type(config.commit_types, function(selected_type)
							if selected_type then
								context = "Commit type: " .. selected_type .. "\n\n" .. context
							end
							generate(context, done_loading)
						end)
					else
						generate(context, done_loading)
					end
				end)
			end
			git.status(function(res)
				status = res
				done()
			end)
			git.diff(true, config.excludes, function(res)
				diff = res
				done()
			end)
		end)
	end)
end

---Generate a commit message for `context` (git status + diff), offering
---recovery when the AI command fails (e.g. an upstream provider outage):
---retry, or write the message by hand.
---The loading float stays up while a generation is in flight; `done_loading`
---is called only on terminal outcomes.
---@param context string
---@param done_loading fun()
generate = function(context, done_loading)
	ai.generate(context, config.provider, provider_opts(), function(gen)
		defer(function()
			if gen.code == 0 then
				local msg = (gen.stdout or ""):gsub("%s+$", "")
				if msg == "" then
					done_loading()
					vim.notify("AI returned an empty message", vim.log.levels.ERROR)
					return
				end
				done_loading()
				ui.open_commit_buf(msg, config.ui, commit_message)
				return
			end

			local err = ai.extract_error(gen.stderr or "")
			vim.ui.select({ "Retry", "Write message manually", "Cancel" }, {
				prompt = "AI command failed: " .. err,
			}, function(choice)
				if choice == "Retry" then
					generate(context, done_loading)
				else
					done_loading()
					if choice == "Write message manually" then
						ui.open_commit_buf("", config.ui, commit_message)
					end
				end
			end)
		end)
	end)
end

---Commit the user's final message.
---@param message string
commit_message = function(message)
	git.commit(message, function(res)
		defer(function()
			if res.code == 0 then
				vim.notify("Committed: " .. message:gsub("\n.*", ""), vim.log.levels.INFO)
			else
				vim.notify("git commit failed: " .. (res.stderr or ""), vim.log.levels.ERROR)
			end
		end)
	end)
end

---Stage the chosen unstaged/untracked files, then commit the staged diff.
---@param files { path: string, status: string }[]
local function stage_and_commit(files)
	git.stage(
		vim.tbl_map(function(f)
			return f.path
		end, files),
		function(result)
			defer(function()
				if result.code ~= 0 then
					vim.notify("git add failed: " .. (result.stderr or ""), vim.log.levels.ERROR)
					return
				end
				commit_staged()
			end)
		end
	)
end

---Entry point. mode is one of:
---  "all"    -- `git add -A`, then commit the staged diff
---  "staged" -- commit the already-staged diff (never stages)
---  "select" -- pick unstaged/untracked files, stage them, then commit
---@param mode? "all" | "staged" | "select"
M.commit = function(mode)
	mode = mode or "all"
	if mode ~= "all" and mode ~= "staged" and mode ~= "select" then
		vim.notify(("Unknown commit mode: %s"):format(mode), vim.log.levels.ERROR)
		return
	end
	if not git.in_repo() then
		vim.notify("Not inside a git repository", vim.log.levels.ERROR)
		return
	end

	if mode == "select" then
		local files = git.unstaged()
		if #files == 0 then
			vim.notify("No unstaged or untracked files", vim.log.levels.WARN)
			return
		end
		ui.select_files(files, function(chosen)
			if chosen then
				stage_and_commit(chosen)
			end
		end)
		return
	end

	if mode == "all" then
		git.stage_all(function(result)
			defer(function()
				if result.code ~= 0 then
					vim.notify("git add failed: " .. (result.stderr or ""), vim.log.levels.ERROR)
					return
				end
				commit_staged()
			end)
		end)
		return
	end

	commit_staged()
end

return M
