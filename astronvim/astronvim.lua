-- AstroNvim, installed by the astronvim package as the system-wide Neovim
-- config (/etc/xdg/nvim/init.lua). Neovim reads it only when the user has no
-- ~/.config/nvim/init.lua (or init.vim), so a user's own config always wins.
-- To customise it, start from the AstroNvim template:
--   git clone --depth 1 https://github.com/AstroNvim/template ~/.config/nvim
--
-- Plugins are installed per user, on first start, into
-- ~/.local/share/nvim/lazy, which needs git and network access.

local data = vim.fn.stdpath "data"
local lazypath = vim.env.LAZY or data .. "/lazy/lazy.nvim"

if not (vim.env.LAZY or vim.uv.fs_stat(lazypath)) then
  -- stylua: ignore
  local result = vim.fn.system({ "git", "clone", "--filter=blob:none", "https://github.com/folke/lazy.nvim.git", "--branch=stable", lazypath })
  if vim.v.shell_error ~= 0 then
    -- stylua: ignore
    vim.api.nvim_echo({ { ("Error cloning lazy.nvim:\n%s\n"):format(result), "ErrorMsg" }, { "Press any key to exit...", "MoreMsg" } }, true, {})
    vim.fn.getchar()
    vim.cmd.quit()
  end
end

vim.opt.rtp:prepend(lazypath)

-- Treesitter parsers from the system, used in place of ones nvim-treesitter
-- would compile, which needs a C compiler: Neovim's own, and Fedora's
-- libtree-sitter-* packages. nvim-treesitter (and AstroNvim, which asks it)
-- counts a parser as installed only when it is in its install directory, so
-- the system library is linked there as <lang>.so, with nvim-treesitter's
-- queries for the language beside it, as its own install would leave them.
-- Nothing is linked where a file already is, so a parser the user compiles,
-- or links, wins. Between them these cover AstroNvim's ensure_installed.
do
  local site = data .. "/site"
  -- nvim-treesitter is cloned on first start, so these may point at nothing
  -- until then
  local queries = data .. "/lazy/nvim-treesitter/runtime/queries"

  local function link(target, name)
    if not vim.uv.fs_lstat(name) then
      vim.fn.mkdir(vim.fs.dirname(name), "p")
      vim.uv.fs_symlink(target, name)
    end
  end

  local function find(pattern)
    for _, dir in ipairs { "/usr/lib64", "/usr/lib" } do
      local found = vim.fn.glob(dir .. "/" .. pattern, false, true)[1]
      if found then return found end
    end
  end

  local parsers = {}
  for _, lang in ipairs { "c", "lua", "markdown", "markdown_inline", "query", "vim", "vimdoc" } do
    parsers[lang] = find("nvim/parser/" .. lang .. ".so")
  end
  -- Requires in the spec
  for _, lang in ipairs {
    "bash", "cmake", "cpp", "css", "go", "html", "javascript", "json", "python", "rust", "toml", "tsx",
    "typescript", "yaml",
  } do
    parsers[lang] = find("libtree-sitter-" .. lang .. ".so.[0-9]*")
  end

  for lang, lib in pairs(parsers) do
    link(lib, site .. "/parser/" .. lang .. ".so")
    link(queries .. "/" .. lang, site .. "/queries/" .. lang)
  end
  -- Queries only, which those of javascript, typescript, tsx and html inherit
  for _, lang in ipairs { "ecma", "jsx", "html_tags" } do
    link(queries .. "/" .. lang, site .. "/queries/" .. lang)
  end
end

if not pcall(require, "lazy") then
  -- stylua: ignore
  vim.api.nvim_echo({ { ("Unable to load lazy from: %s\n"):format(lazypath), "ErrorMsg" }, { "Press any key to exit...", "MoreMsg" } }, true, {})
  vim.fn.getchar()
  vim.cmd.quit()
end

require("lazy").setup({
  {
    "AstroNvim/AstroNvim",
    version = "^6",
    import = "astronvim.plugins",
    opts = {
      mapleader = " ",
      maplocalleader = ",",
      icons_enabled = true, -- needs a Nerd Font in the terminal, as zellij's desktop entry has
      pin_plugins = nil,
      update_notifications = true,
    },
  },
  -- clangd is the system one from clang-tools-extra, on every architecture
  -- (Mason has no build of it for aarch64 Linux), and is never downloaded by
  -- Mason: it is called by its full path, since Mason puts its own bin
  -- directory first on PATH, and taken out of Mason's install lists.
  {
    "AstroNvim/astrolsp",
    opts = function(_, opts)
      if vim.fn.executable "/usr/bin/clangd" == 1 then
        opts.servers = opts.servers or {}
        table.insert(opts.servers, "clangd")
        opts.config = opts.config or {}
        opts.config.clangd = vim.tbl_deep_extend("force", opts.config.clangd or {}, { cmd = { "/usr/bin/clangd" } })
      end
    end,
  },
  {
    "mason-org/mason-lspconfig.nvim",
    opts = function(_, opts)
      opts.ensure_installed = vim.tbl_filter(function(name) return name ~= "clangd" end, opts.ensure_installed or {})
    end,
  },
  {
    "WhoIsSethDaniel/mason-tool-installer.nvim",
    opts = function(_, opts)
      opts.ensure_installed = vim.tbl_filter(function(tool)
        local name = type(tool) == "table" and tool[1] or tool
        return name ~= "clangd"
      end, opts.ensure_installed or {})
    end,
  },
} --[[@as LazySpec]], {
  -- The default, stdpath("config"), is the user's ~/.config/nvim. Creating it
  -- there would not stop this config loading, but keep the lockfile with the
  -- plugins it pins.
  lockfile = data .. "/lazy-lock.json",
  install = { colorscheme = { "astrotheme", "habamax" } },
  ui = { backdrop = 100 },
  performance = {
    rtp = {
      disabled_plugins = {
        "gzip",
        "netrwPlugin",
        "tarPlugin",
        "tohtml",
        "zipPlugin",
      },
    },
  },
} --[[@as LazyConfig]])
