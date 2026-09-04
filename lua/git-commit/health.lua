local M = {}

function M.check()
	vim.health.start("git-commit.nvim")

	local v = vim.version()
	if v.major == 0 and v.minor < 10 then
		vim.health.error("Neovim 0.10+ required", "Uses vim.system, vim.health. Found " .. vim.inspect(v))
	else
		vim.health.ok(("Neovim %d.%d.%d"):format(v.major, v.minor, v.patch))
	end

	if vim.fn.executable("git") == 1 then
		vim.health.ok("git found")
	else
		vim.health.error("git not found", "Install git and ensure it is on PATH")
	end

	local gc = require("git-commit")
	local cfg = gc.get_config()
	local provider = cfg.provider

	if provider == "fabric" then
		local bin = cfg.ai.cmd:match("^%S+")
		if bin and vim.fn.executable(bin) == 1 then
			vim.health.ok(("AI command found: %s"):format(bin))
		else
			vim.health.error(
				("AI command not found: %s"):format(bin or cfg.ai.cmd),
				"Install it, or override with setup({ ai = { cmd = '...' } })"
			)
		end
	elseif provider == "ollama" then
		if vim.fn.executable("curl") == 1 then
			vim.health.ok("curl found")
		else
			vim.health.error("curl not found", "Install curl for Ollama provider")
		end
		if cfg.ollama.model and cfg.ollama.model ~= "" then
			vim.health.ok(("Ollama model: %s"):format(cfg.ollama.model))
		else
			vim.health.error("Ollama model not set", "Set setup({ ollama = { model = '...' } })")
		end
		vim.health.ok(("Ollama URL: %s"):format(cfg.ollama.base_url))
	elseif provider == "openai" then
		if vim.fn.executable("curl") == 1 then
			vim.health.ok("curl found")
		else
			vim.health.error("curl not found", "Install curl for OpenAI provider")
		end
		if cfg.openai.api_key and cfg.openai.api_key ~= "" then
			vim.health.ok("OpenAI API key set")
		else
			local env_key = vim.env.OPENAI_API_KEY
			if env_key and env_key ~= "" then
				vim.health.ok("OpenAI API key from environment")
			else
				vim.health.error(
					"OpenAI API key not set",
					"Set setup({ openai = { api_key = '...' } }) or export OPENAI_API_KEY"
				)
			end
		end
		if cfg.openai.model and cfg.openai.model ~= "" then
			vim.health.ok(("OpenAI model: %s"):format(cfg.openai.model))
		else
			vim.health.error("OpenAI model not set", "Set setup({ openai = { model = '...' } })")
		end
	elseif provider == "anthropic" then
		if vim.fn.executable("curl") == 1 then
			vim.health.ok("curl found")
		else
			vim.health.error("curl not found", "Install curl for Anthropic provider")
		end
		if cfg.anthropic.api_key and cfg.anthropic.api_key ~= "" then
			vim.health.ok("Anthropic API key set")
		else
			local env_key = vim.env.ANTHROPIC_API_KEY
			if env_key and env_key ~= "" then
				vim.health.ok("Anthropic API key from environment")
			else
				vim.health.error(
					"Anthropic API key not set",
					"Set setup({ anthropic = { api_key = '...' } }) or export ANTHROPIC_API_KEY"
				)
			end
		end
		if cfg.anthropic.model and cfg.anthropic.model ~= "" then
			vim.health.ok(("Anthropic model: %s"):format(cfg.anthropic.model))
		else
			vim.health.error("Anthropic model not set", "Set setup({ anthropic = { model = '...' } })")
		end
	else
		vim.health.error("Unknown provider: " .. tostring(provider))
	end
end

return M
