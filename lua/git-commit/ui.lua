local M = {}

---Close a float window and its buffer. The buffer may already be wiped
---(`bufhidden = "wipe"` removes it when the last window closes), so the
---delete must be guarded against invalid ids.
---@param win integer
---@param buf integer
local function close_float(win, buf)
	if vim.api.nvim_win_is_valid(win) then
		vim.api.nvim_win_close(win, true)
	end
	if vim.api.nvim_buf_is_valid(buf) then
		vim.api.nvim_buf_delete(buf, { force = true })
	end
end

---@param msg string
---@param ui { spinner_width: integer, spinner_height: integer }
M.show_loading = function(msg, ui)
	msg = msg or "Generating commit message..."
	local track_len = 30
	local inner_width = ui.spinner_width - 2
	local msg_pad = string.rep(" ", math.floor((inner_width - #msg) / 2))
	local bar_pad = string.rep(" ", math.floor((inner_width - track_len) / 2))

	local buf = vim.api.nvim_create_buf(false, true)
	vim.bo[buf].buftype = "nofile"
	vim.bo[buf].bufhidden = "wipe"
	vim.bo[buf].swapfile = false

	vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
		msg_pad .. msg,
		"",
		"",
	})

	local win = vim.api.nvim_open_win(buf, false, {
		relative = "editor",
		width = ui.spinner_width,
		height = ui.spinner_height,
		row = math.floor((vim.o.lines - ui.spinner_height) / 2),
		col = math.floor((vim.o.columns - ui.spinner_width) / 2),
		style = "minimal",
		title = " Commit ",
		title_pos = "center",
		border = "rounded",
		focusable = false,
	})

	local timer = assert(vim.uv.new_timer())
	local is_closed = false

	local function cleanup()
		if is_closed then
			return
		end
		is_closed = true
		if timer and not timer:is_closing() then
			timer:stop()
			timer:close()
		end
		if vim.api.nvim_win_is_valid(win) then
			vim.api.nvim_win_close(win, true)
		end
		if vim.api.nvim_buf_is_valid(buf) then
			vim.api.nvim_buf_delete(buf, { force = true })
		end
	end

	vim.api.nvim_create_autocmd("BufWipeout", {
		buffer = buf,
		once = true,
		callback = cleanup,
	})

	local pos, dir = 1, 1
	timer:start(0, 60, function()
		vim.schedule(function()
			if is_closed or not vim.api.nvim_buf_is_valid(buf) then
				cleanup()
				return
			end
			local bar = {}
			for j = 1, track_len do
				bar[j] = ({ "░", "▒", "▓", "█", "▓", "▒", "░" })[j - pos + 4] or " "
			end
			vim.api.nvim_buf_set_lines(buf, 2, 3, false, { bar_pad .. table.concat(bar) })
			if pos >= track_len then
				dir = -1
			elseif pos <= 1 then
				dir = 1
			end
			pos = pos + dir
		end)
	end)

	return win, cleanup
end

---Open an editable float for the generated message.
---@param msg string
---@param ui { editor_width: integer }
---@param on_commit fun(message: string)
M.open_commit_buf = function(msg, ui, on_commit)
	local buf = vim.api.nvim_create_buf(false, true)
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(msg, "\n"))
	vim.bo[buf].buftype = "nofile"
	vim.bo[buf].bufhidden = "wipe"
	vim.bo[buf].swapfile = false
	vim.bo[buf].undolevels = 10
	vim.bo[buf].modifiable = true

	local win_h = math.min(vim.api.nvim_buf_line_count(buf) + 2, vim.o.lines - 4)
	local win_w = math.min(ui.editor_width, vim.o.columns - 4)
	local win = vim.api.nvim_open_win(buf, true, {
		relative = "editor",
		width = win_w,
		height = win_h,
		row = math.floor((vim.o.lines - win_h) / 2),
		col = math.floor((vim.o.columns - win_w) / 2),
		style = "minimal",
		title = " Commit Message (CR: commit, q: cancel) ",
		title_pos = "center",
		border = "rounded",
	})

	local function do_commit()
		local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
		local message = table.concat(lines, "\n"):match("^%s*(.-)%s*$")
		if message == "" then
			vim.notify("Empty commit message", vim.log.levels.WARN)
			return
		end
		close_float(win, buf)
		on_commit(message)
	end

	local function do_cancel()
		close_float(win, buf)
		vim.notify("Commit cancelled", vim.log.levels.INFO)
	end

	vim.keymap.set("n", "<CR>", do_commit, { buffer = buf, desc = "Confirm commit" })
	vim.keymap.set("n", "q", do_cancel, { buffer = buf, desc = "Cancel commit" })
end

---Checkbox list of unstaged/untracked files to stage.
---`x`/`<Space>` toggles, `a` selects all, `<CR>` confirms, `q` cancels.
---@param files { path: string, status: string }[]
---@param on_done fun(chosen: { path: string, status: string }[] | nil)
M.select_files = function(files, on_done)
	local buf = vim.api.nvim_create_buf(false, true)
	vim.bo[buf].buftype = "nofile"
	vim.bo[buf].bufhidden = "wipe"
	vim.bo[buf].swapfile = false

	local win
	local selected = {}
	local function render()
		local lines = {}
		for i, f in ipairs(files) do
			lines[i] = string.format("[%s] %s  %s", selected[i] and "x" or " ", f.status, f.path)
		end
		vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	end

	local function toggle()
		local line = vim.api.nvim_win_get_cursor(0)[1]
		selected[line] = not selected[line]
		render()
		if line < #files then
			vim.api.nvim_win_set_cursor(0, { line + 1, 0 })
		end
	end

	local function select_all()
		for i = 1, #files do
			selected[i] = true
		end
		render()
	end

	local function confirm()
		local chosen = {}
		for i, f in ipairs(files) do
			if selected[i] then
				chosen[#chosen + 1] = f
			end
		end
		if #chosen == 0 then
			vim.notify("No files selected", vim.log.levels.WARN)
			return
		end
		close_float(win, buf)
		on_done(chosen)
	end

	local function cancel()
		close_float(win, buf)
		on_done(nil)
	end

	render()
	local win_h = math.min(#files + 2, vim.o.lines - 4)
	win = vim.api.nvim_open_win(buf, true, {
		relative = "editor",
		width = math.min(80, vim.o.columns - 4),
		height = win_h,
		row = math.floor((vim.o.lines - win_h) / 2),
		col = math.floor((vim.o.columns - math.min(80, vim.o.columns - 4)) / 2),
		style = "minimal",
		title = " Select files to stage (x: toggle, a: all, CR: commit, q: cancel) ",
		title_pos = "center",
		border = "rounded",
	})

	vim.keymap.set("n", "x", toggle, { buffer = buf, desc = "Toggle file" })
	vim.keymap.set("n", "<Space>", toggle, { buffer = buf, desc = "Toggle file" })
	vim.keymap.set("n", "a", select_all, { buffer = buf, desc = "Select all" })
	vim.keymap.set("n", "<CR>", confirm, { buffer = buf, desc = "Stage and commit" })
	vim.keymap.set("n", "q", cancel, { buffer = buf, desc = "Cancel" })
end

---Show a commit type picker via vim.ui.select.
---Calls on_done with the selected type key, or nil if user cancelled.
---@param types { key: string, description: string }[]
---@param on_done fun(selected: string | nil)
M.select_commit_type = function(types, on_done)
	local labels = {}
	for _, t in ipairs(types) do
		labels[#labels + 1] = t.key .. " - " .. t.description
	end
	vim.ui.select(labels, { prompt = "Commit type" }, function(choice)
		if not choice then
			on_done(nil)
			return
		end
		local idx = nil
		for i, label in ipairs(labels) do
			if label == choice then
				idx = i
				break
			end
		end
		on_done(idx and types[idx].key or nil)
	end)
end

return M
