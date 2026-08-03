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
	ai = {
		cmd = "fabric -sp summarize_git_diff", -- shell command, status+diff piped to stdin
	},
	ui = {
		editor_width = 80,
		spinner_width = 40,
		spinner_height = 3,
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
