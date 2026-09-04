local prompt = require("git-commit.prompt")
local M = {}

-- helpers

---Run curl and call cb with { code, stdout, stderr }.
---@param args string[]
---@param cb fun(result: any)
local function curl(args, cb)
	vim.system(args, { text = true }, cb)
end

---Encode a Lua value as a JSON string.
---@param v any
---@return string
local function json(v)
	return vim.json.encode(v)
end

-- fabric

M.fabric = {}

---@param cmd string
---@return boolean
M.fabric.executable = function(cmd)
	local bin = cmd:match("^%S+")
	return bin ~= nil and vim.fn.executable(bin) == 1
end

---@param context string
---@param opts { cmd: string }
---@param cb fun(result: any)
M.fabric.generate = function(context, opts, cb)
	vim.system({ "sh", "-c", opts.cmd }, { stdin = context, text = true }, cb)
end

-- ollama

M.ollama = {}

---@return boolean
M.ollama.executable = function()
	return vim.fn.executable("curl") == 1
end

---@param context string
---@param opts { base_url: string, model: string, system_prompt?: string }
---@param cb fun(result: any)
M.ollama.generate = function(context, opts, cb)
	local body = json({
		model = opts.model,
		messages = {
			{ role = "system", content = opts.system_prompt or prompt.system_prompt },
			{ role = "user", content = context },
		},
		stream = false,
	})
	curl({
		"curl",
		"-s",
		"-X",
		"POST",
		opts.base_url .. "/api/chat",
		"-H",
		"Content-Type: application/json",
		"-d",
		body,
	}, function(res)
		if res.code ~= 0 then
			cb(res)
			return
		end
		local ok, decoded = pcall(vim.json.decode, res.stdout)
		if not ok or type(decoded) ~= "table" then
			cb({ code = 1, stderr = "Failed to parse Ollama response" })
			return
		end
		if decoded.error then
			local err = decoded.error
			if type(err) == "table" then
				err = err.message or err.error or vim.inspect(err)
			end
			cb({ code = 1, stderr = tostring(err) })
			return
		end
		local msg = decoded.message and decoded.message.content
		if not msg or msg == "" then
			cb({ code = 1, stderr = "Ollama returned empty message" })
			return
		end
		cb({ code = 0, stdout = msg })
	end)
end

-- openai

M.openai = {}

---@return boolean
M.openai.executable = function()
	return vim.fn.executable("curl") == 1
end

---@param context string
---@param opts { api_key: string, base_url: string, model: string, system_prompt?: string }
---@param cb fun(result: any)
M.openai.generate = function(context, opts, cb)
	local body = json({
		model = opts.model,
		messages = {
			{ role = "system", content = opts.system_prompt or prompt.system_prompt },
			{ role = "user", content = context },
		},
		stream = false,
	})
	curl({
		"curl",
		"-s",
		"-X",
		"POST",
		opts.base_url .. "/v1/chat/completions",
		"-H",
		"Content-Type: application/json",
		"-H",
		"Authorization: Bearer " .. opts.api_key,
		"-d",
		body,
	}, function(res)
		if res.code ~= 0 then
			cb(res)
			return
		end
		local ok, decoded = pcall(vim.json.decode, res.stdout)
		if not ok or type(decoded) ~= "table" then
			cb({ code = 1, stderr = "Failed to parse OpenAI response" })
			return
		end
		if decoded.error then
			local err = decoded.error
			if type(err) == "table" then
				err = err.message or err.error or vim.inspect(err)
			end
			cb({ code = 1, stderr = tostring(err) })
			return
		end
		local choice = decoded.choices and decoded.choices[1]
		local msg = choice and choice.message and choice.message.content
		if not msg or msg == "" then
			cb({ code = 1, stderr = "OpenAI returned empty message" })
			return
		end
		cb({ code = 0, stdout = msg })
	end)
end

M.anthropic = {}

M.anthropic.executable = function()
	return vim.fn.executable("curl") == 1
end

M.anthropic.generate = function(context, opts, cb)
	local body = vim.json.encode({
		model = opts.model,
		max_tokens = opts.max_tokens or 1024,
		system = opts.system_prompt or prompt.system_prompt,
		messages = { { role = "user", content = context } },
	})
	local args = {
		"-s",
		"--max-time",
		"60",
		"-X",
		"POST",
		"-H",
		"Content-Type: application/json",
		"-H",
		"x-api-key: " .. opts.api_key,
		"-H",
		"anthropic-version: 2023-06-01",
		"-d",
		body,
		"https://api.anthropic.com/v1/messages",
	}
	vim.system(args, { text = true }, function(res)
		if res.code ~= 0 then
			cb(res)
			return
		end
		local ok, decoded = pcall(vim.json.decode, res.stdout)
		if not ok or type(decoded) ~= "table" then
			cb({ code = 1, stderr = "Failed to parse Anthropic response" })
			return
		end
		if decoded.error then
			local err = decoded.error
			if type(err) == "table" then
				err = err.message or err.error or vim.inspect(err)
			end
			cb({ code = 1, stderr = tostring(err) })
			return
		end
		local content = decoded.content and decoded.content[1]
		local msg = content and content.text
		if not msg or msg == "" then
			cb({ code = 1, stderr = "Anthropic returned empty message" })
			return
		end
		cb({ code = 0, stdout = msg })
	end)
end

return M
