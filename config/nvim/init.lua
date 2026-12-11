vim.opt.termguicolors = true
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1

vim.g.vimwiki_list = {
  { path = "~/var/work/wiki" },
}

vim.g.vimtex_view_method = vim.fn.has("mac") == 1 and "skim" or "zathura"
vim.g.vimtex_compiler_method = "latexmk"
vim.g.vimtex_quickfix_mode = 0
vim.g.tex_conceal = "abdmg"
vim.g.vimtex_imaps_enabled = 1

require("mini.pairs").setup()

require("nvim-tree").setup({
  view = { width = 30, side = "left" },
})

require("lualine").setup({
  options = {
    icons_enabled = true,
    component_separators = "|",
    section_separators = "",
  },
})

vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.mouse = "a"
vim.opt.clipboard = "unnamedplus"
vim.opt.history = 1000
vim.opt.swapfile = false
vim.opt.backup = false
vim.opt.undofile = true
vim.opt.scrolloff = 8

vim.opt.tabstop = 2
vim.opt.shiftwidth = 2
vim.opt.expandtab = true
vim.opt.autoindent = true
vim.opt.smartindent = true

vim.opt.hlsearch = true
vim.opt.incsearch = true
vim.opt.ignorecase = true
vim.opt.smartcase = true

vim.g.mapleader = " "

local keymap = vim.keymap.set
local opts = { silent = true }

keymap("n", "<leader><CR>", ":noh<CR>", opts)
keymap("n", "<leader>w", ":w<CR>", opts)
keymap("n", "<leader>q", ":q<CR>", opts)
keymap("n", "<leader>ll", "<cmd>VimtexCompile<cr>", opts)
keymap("n", "<leader>lv", "<cmd>VimtexView<cr>", opts)

keymap("n", "<C-h>", "<C-w>h", opts)
keymap("n", "<C-j>", "<C-w>j", opts)
keymap("n", "<C-k>", "<C-w>k", opts)
keymap("n", "<C-l>", "<C-w>l", opts)

keymap("n", "<S-l>", ":bnext<CR>", opts)
keymap("n", "<S-h>", ":bprevious<CR>", opts)
keymap("n", "<C-b>", ":NvimTreeToggle<CR>", opts)

local lsp_servers = {
  lua_ls = "lua-language-server",
  pyright = "pyright-langserver",
  ts_ls = "typescript-language-server",
  nil_ls = "nil",
  clangd = "clangd",
  rust_analyzer = "rust-analyzer",
  gopls = "gopls",
  bashls = "bash-language-server",
  html = "vscode-html-language-server",
  cssls = "vscode-css-language-server",
  jsonls = "vscode-json-language-server",
  yamlls = "yaml-language-server",
  taplo = "taplo",
  dockerls = "docker-langserver",
}

local available_lsps = {}
for server, bin in pairs(lsp_servers) do
  if vim.fn.executable(bin) == 1 then
    table.insert(available_lsps, server)
  end
end
if #available_lsps > 0 then
  vim.lsp.enable(available_lsps)
end

vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(args)
    local buf_opts = { buffer = args.buf }
    keymap("n", "gd", vim.lsp.buf.definition, buf_opts)
    keymap("n", "K", vim.lsp.buf.hover, buf_opts)
    keymap("n", "<leader>rn", vim.lsp.buf.rename, buf_opts)
    keymap("n", "<leader>ca", vim.lsp.buf.code_action, buf_opts)
  end,
})
