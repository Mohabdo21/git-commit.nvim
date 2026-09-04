# git-commit.nvim

AI-assisted git commits with a selectable staging flow. Generate a commit message from your git status and staged diff with an AI CLI (default: [fabric](https://github.com/danielmiessler/fabric)), review and edit it in a float, and commit.

Neovim 0.10+. No runtime dependencies.

## Requirements

- `git`
- An AI CLI that reads git status + diff on stdin and prints a commit message, e.g. `fabric -sp summarize_git_diff`

## Install

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
	"Mohabdo21/git-commit.nvim",
	config = function()
		require("git-commit").setup()
	end,
}
```

With [packer.nvim](https://github.com/wbthomason/packer.nvim):

```lua
use {
	"Mohabdo21/git-commit.nvim",
	config = function()
		require("git-commit").setup()
	end,
}
```

## Usage

Three modes, matching the git stage/commit workflow:

| Mode     | Action                                                                   |
| -------- | ------------------------------------------------------------------------ |
| `all`    | `git add -A`, then commit the staged diff                                |
| `staged` | Commit the already-staged diff (never stages)                            |
| `select` | Checkbox list of unstaged/untracked files; stage your picks, then commit |

Default keymaps (set `vim.g.git_commit_no_default_keymaps = true` before startup to disable):

- `<leader>gc` - commit all
- `<leader>gC` - commit staged
- `<leader>gs` - select files to stage, then commit

Commands:

- `:GitCommit`
- `:GitCommitStaged`
- `:GitCommitSelect`

In the file-selection float: `x`/`<Space>` toggles a file, `a` selects all, `<CR>` stages the selection and commits, `q` cancels.

In the message float: `<CR>` commits, `q` cancels.

## Configuration

```lua
require("git-commit").setup({
	excludes = { -- pathspecs excluded from the AI diff
		":^go.sum",
		":^**/uv.lock",
		":^**/bun.lock",
	},
	provider = "fabric", -- "fabric" | "ollama" | "openai" | "anthropic"
	prompt = nil, -- custom system prompt: string or list of lines (nil = built-in default)
	commit_types = { -- commit type picker (nil = skip picker)
		{ key = "feat", description = "A new feature" },
		{ key = "fix", description = "A bug fix" },
		{ key = "docs", description = "Documentation changes" },
		{ key = "refactor", description = "Code restructuring" },
		{ key = "perf", description = "Performance improvement" },
		{ key = "test", description = "Adding or updating tests" },
		{ key = "chore", description = "Other changes" },
	},
	ai = {
		cmd = "fabric -sp summarize_git_diff", -- fabric only
	},
	ollama = {
		base_url = "http://localhost:11434",
		model = "llama3.1",
	},
	openai = {
		api_key = os.getenv("OPENAI_API_KEY"),
		model = "gpt-4o-mini",
	},
	anthropic = {
		api_key = os.getenv("ANTHROPIC_API_KEY"),
		model = "claude-sonnet-4-5-20250514",
		max_tokens = 1024,
	},
	ui = {
		editor_width = 80,
		spinner_width = 40,
		spinner_height = 3,
	},
})
```

## Providers

git-commit.nvim supports four AI backends. The default is `fabric`.

### Fabric (default)

Requires [fabric](https://github.com/danielmiessler/fabric) on PATH.

```lua
require("git-commit").setup({
	provider = "fabric",
	ai = { cmd = "fabric -sp summarize_git_diff" },
})
```

### Ollama (local, free)

Requires `curl` and a running [Ollama](https://ollama.com/) instance.

```lua
require("git-commit").setup({
	provider = "ollama",
	ollama = {
		base_url = "http://localhost:11434",
		model = "llama3.1",
	},
})
```

### OpenAI

Requires `curl` and an API key.

```lua
require("git-commit").setup({
	provider = "openai",
	openai = {
		api_key = os.getenv("OPENAI_API_KEY"),
		base_url = "https://api.openai.com",
		model = "gpt-4o-mini",
	},
})
```

### Anthropic

Requires `curl` and an API key.

```lua
require("git-commit").setup({
	provider = "anthropic",
	anthropic = {
		api_key = os.getenv("ANTHROPIC_API_KEY"),
		model = "claude-sonnet-4-5-20250514",
		max_tokens = 1024,
	},
})
```

## Custom system prompt

Override the built-in system prompt with `prompt`. Accepts a string or a list of lines (joined with newlines):

```lua
require("git-commit").setup({
	prompt = "Write a short commit message in imperative mood. No explanation, just the message.",

	-- or multiline:
	prompt = {
		"You are an expert developer.",
		"Write a concise commit message.",
		"Follow conventional commit format.",
	},
})
```

## Commit type picker

Set `commit_types` to show a picker before generation. Selecting a type prefixes the commit context with `Commit type: <key>`. Set it to `nil` to skip the picker.

```lua
require("git-commit").setup({
	commit_types = {
		{ key = "feat", description = "A new feature" },
		{ key = "fix", description = "A bug fix" },
		{ key = "docs", description = "Documentation changes" },
	},
})
```

## Programmatic use

```lua
require("git-commit").commit("staged") -- "all" | "staged" | "select"
```

## Health

`:checkhealth git-commit` verifies the Neovim version, `git`, and the AI command.

## Tests

```sh
nvim --headless --clean -l tests/test.lua
```
