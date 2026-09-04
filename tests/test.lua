-- Minimal headless self-check for git-commit.nvim pure logic.
-- Run: nvim --headless --clean -l tests/test.lua

vim.opt.rtp:prepend(vim.fn.getcwd())

local git = require("git-commit.git")
local ai = require("git-commit.ai")
local gc = require("git-commit")
local ui = require("git-commit.ui")

local failures = 0

local function eq(name, got, want)
	local function dump(v)
		return vim.inspect(v):gsub("%s+", " ")
	end
	if vim.deep_equal(got, want) then
		print("ok   " .. name)
	else
		failures = failures + 1
		print(("FAIL %s\n  got:  %s\n  want: %s"):format(name, dump(got), dump(want)))
	end
end

eq("diff_args unstaged", git.diff_args(false, { ":^go.sum" }), { "git", "diff", "--no-color", "--", ":^go.sum" })
eq(
	"diff_args staged",
	git.diff_args(true, { ":^go.sum", ":^**/uv.lock" }),
	{ "git", "diff", "--no-color", "--cached", "--", ":^go.sum", ":^**/uv.lock" }
)
eq("diff_args empty excludes", git.diff_args(false, {}), { "git", "diff", "--no-color", "--" })
eq("commit_args", git.commit_args("feat: x"), { "git", "commit", "-m", "feat: x" })
eq("stage_args", git.stage_args({ "a.lua", "b c.lua" }), { "git", "add", "--", "a.lua", "b c.lua" })
eq("executable fabric false", ai.executable("fabric", { cmd = "definitely-not-a-real-cmd-xyz" }), false)
eq("executable fabric true", ai.executable("fabric", { cmd = "sh" }), true)
eq("executable ollama needs curl", ai.executable("ollama", {}), vim.fn.executable("curl") == 1)
eq("executable anthropic needs curl", ai.executable("anthropic", {}), vim.fn.executable("curl") == 1)
eq("config default provider", gc.get_config().provider, "fabric")
eq("config default cmd", gc.get_config().ai.cmd, "fabric -sp summarize_git_diff")
eq("config default ollama model", gc.get_config().ollama.model, "llama3.1")
eq("config default openai model", gc.get_config().openai.model, "gpt-4o-mini")
eq("config default anthropic model", gc.get_config().anthropic.model, "claude-sonnet-4-5-20250514")
eq("config default anthropic max_tokens", gc.get_config().anthropic.max_tokens, 1024)

-- commit() with an invalid mode must short-circuit before touching git.
do
	local gitm = require("git-commit.git")
	local real_in_repo = gitm.in_repo
	local touched = false
	gitm.in_repo = function()
		return true
	end
	local real_has_staged = gitm.has_staged
	gitm.has_staged = function()
		touched = true
	end
	gc.commit("bogus-mode")
	vim.wait(50)
	gitm.in_repo = real_in_repo
	gitm.has_staged = real_has_staged
	eq("invalid mode short-circuits", touched, false)
end

-- extract_error: JSON payload -> human message; garbage -> trimmed stderr
local raw_err =
	'received error while streaming: {"code":502,"message":"Upstream error from Nvidia: ResourceExhausted: Worker local total request limit reached (32/32)","metadata":{"error_type":"provider_unavailable"}}'
eq(
	"extract_error parses JSON message",
	ai.extract_error(raw_err),
	"received error while streaming: Upstream error from Nvidia: ResourceExhausted: Worker local total request limit reached (32/32)"
)
eq("extract_error passthrough non-JSON", ai.extract_error("boom\n"), "boom")
eq("extract_error empty", ai.extract_error(""), "")

-- ai.generate routes to the configured provider and rejects unknown ones
do
	local providers = require("git-commit.providers")
	local real_ollama = providers.ollama.generate
	local real_openai = providers.openai.generate
	local real_anthropic = providers.anthropic.generate
	local ollama_args, openai_args, anthropic_args
	providers.ollama.generate = function(context, opts, cb)
		ollama_args = { context, opts, cb }
	end
	providers.openai.generate = function(context, opts, cb)
		openai_args = { context, opts, cb }
	end
	providers.anthropic.generate = function(context, opts, cb)
		anthropic_args = { context, opts, cb }
	end

	ai.generate("ctx", "ollama", { model = "x" }, function() end)
	eq(
		"generate routes to ollama",
		{ ollama_args[1], ollama_args[2], type(ollama_args[3]) },
		{ "ctx", { model = "x" }, "function" }
	)
	eq("generate does not route to openai", openai_args, nil)

	ai.generate("ctx", "openai", {}, function() end)
	eq("generate routes to openai", { openai_args[1], openai_args[2], type(openai_args[3]) }, { "ctx", {}, "function" })

	ai.generate("ctx", "anthropic", { model = "claude" }, function() end)
	eq(
		"generate routes to anthropic",
		{ anthropic_args[1], anthropic_args[2], type(anthropic_args[3]) },
		{ "ctx", { model = "claude" }, "function" }
	)

	local bogus_err
	ai.generate("ctx", "bogus", {}, function(res)
		bogus_err = res
	end)
	eq("generate rejects unknown provider", bogus_err, { code = 1, stderr = "Unknown provider: bogus" })

	providers.ollama.generate = real_ollama
	providers.openai.generate = real_openai
	providers.anthropic.generate = real_anthropic
end

-- Float buffers must close cleanly: the window wipe also wipes the buffer
-- (bufhidden=wipe), so close_float must guard the delete. Regression for
-- E5108 "Invalid buffer id" in select_files/open_commit_buf.
local tc = function(s)
	return vim.api.nvim_replace_termcodes(s, true, false, true)
end

do
	local chosen = false
	ui.select_files({ { path = "a.txt", status = "M" }, { path = "b.txt", status = "?" } }, function(sel)
		chosen = sel and #sel or 0
	end)
	vim.api.nvim_feedkeys(tc("x"), "x", false)
	vim.api.nvim_feedkeys(tc("<CR>"), "x", false)
	eq("select_files closes clean and calls on_done", chosen, 1)
end

do
	local got = nil
	ui.open_commit_buf("feat: x", { editor_width = 80 }, function(msg)
		got = msg
	end)
	vim.api.nvim_feedkeys(tc("<CR>"), "x", false)
	eq("commit buf CR calls on_commit", got, "feat: x")
end

do
	local got = false
	ui.open_commit_buf("feat: x", { editor_width = 80 }, function()
		got = true
	end)
	vim.api.nvim_feedkeys(tc("q"), "x", false)
	vim.wait(50)
	eq("commit buf q cancels (no on_commit)", got, false)
end

-- Loading float stays up while the AI command is in flight and is only torn
-- down at a terminal outcome. Regression: it used to close right after git
-- diff, so no spinner was visible during the slow AI call.
do
	ai.executable = function()
		return true
	end
	git.has_staged = function(cb)
		cb(true)
	end
	local diff_cb, gen_cb
	local gen_context
	git.diff = function(_staged, _excludes, cb)
		diff_cb = cb
	end
	git.status = function(cb)
		cb({ code = 0, stdout = "M file.lua" })
	end
	ai.generate = function(ctx, _provider, _opts, cb)
		gen_context = ctx
		gen_cb = cb
	end
	local committed = nil
	git.commit = function(msg, cb)
		committed = msg
		cb({ code = 0 })
	end
	ui.open_commit_buf = function(msg, _opts, cb)
		cb(msg)
	end
	local orig_select_commit_type = ui.select_commit_type
	ui.select_commit_type = function(_types, on_done)
		on_done(nil)
	end
	local spinner_closed = false
	local win
	local orig_show_loading = ui.show_loading
	ui.show_loading = function(_msg, _opts)
		win = 1
		return win, function()
			spinner_closed = true
		end
	end

	gc.commit("staged")
	vim.wait(100)
	local shown = win ~= nil
	eq("spinner shown before generation", shown, true)
	diff_cb({ code = 0, stdout = "diff" })
	vim.wait(100)
	eq("spinner still up during AI call", spinner_closed, false)
	eq("status included in AI context", gen_context:find("M file.lua") ~= nil, true)
	eq("diff included in AI context", gen_context:find("diff") ~= nil, true)
	gen_cb({ code = 0, stdout = "feat: spinner" })
	vim.wait(100)
	eq("spinner closed at terminal outcome", spinner_closed, true)
	eq("generation completed", committed, "feat: spinner")
	ui.show_loading = orig_show_loading
	ui.select_commit_type = orig_select_commit_type
end

-- prompt module loads and has content
local prompt = require("git-commit.prompt")
eq("prompt loaded", type(prompt.system_prompt), "string")
eq("prompt non-empty", #prompt.system_prompt > 100, true)
eq("prompt mentions conventional commits", prompt.system_prompt:find("conventional") ~= nil, true)

if failures > 0 then
	print(failures .. " test(s) failed")
	vim.cmd("cq 1")
else
	print("all tests passed")
end
