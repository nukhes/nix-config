_:

{
  hm.modules.common = { pkgs, ... }: {
    programs.neovim = {
      enable = true;
      defaultEditor = true;
      viAlias = true;
      vimAlias = true;

      plugins = with pkgs.vimPlugins; [
        lualine-nvim
        nvim-web-devicons
        nvim-lspconfig
        nvim-tree-lua
        vim-lastplace
        mini-nvim
        vimwiki
        vimtex
      ];

      extraPackages = with pkgs; [
        lua-language-server
        pyright
        typescript-language-server
        nil
      ];

      initLua = ''
        vim.opt.termguicolors = true
        vim.g.loaded_netrw = 1
        vim.g.loaded_netrwPlugin = 1

        vim.g.vimwiki_list = {
          {
            path = "~/var/work/wiki",
          },
        }

        vim.g.vimtex_view_method = "zathura"
        vim.g.vimtex_compiler_method = "latexmk"
        vim.g.vimtex_quickfix_mode = 0
        vim.g.tex_conceal = "abdmg"
        vim.g.vimtex_imaps_enabled = 1

        require("mini.pairs").setup()

        require("nvim-tree").setup({
          view = {
            width = 30,
            side = "left",
          },
        })

        require("lualine").setup({
          options = {
            icons_enabled = true,
            component_separators = "|",
            section_separators = "",
          }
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

        vim.lsp.enable({
          "lua_ls",
          "pyright",
          "ts_ls",
          "nil_ls",
          "clangd",
          "rust_analyzer",
          "gopls",
          "bashls",
          "html",
          "cssls",
          "jsonls",
          "yamlls",
          "taplo",
          "dockerls",
        })

        vim.api.nvim_create_autocmd('LspAttach', {
          callback = function(args)
            local buf_opts = { buffer = args.buf }
            vim.keymap.set('n', 'gd', vim.lsp.buf.definition, buf_opts)
            vim.keymap.set('n', 'K', vim.lsp.buf.hover, buf_opts)
            vim.keymap.set('n', '<leader>rn', vim.lsp.buf.rename, buf_opts)
            vim.keymap.set('n', '<leader>ca', vim.lsp.buf.code_action, buf_opts)
          end,
        })

        vim.api.nvim_create_autocmd("FileType", {
          pattern = "tex",
          callback = function(args)
            vim.opt_local.conceallevel = 2
            vim.opt_local.spell = true
            vim.opt_local.spelllang = "pt_br,en"

            vim.keymap.set({ "i", "n" }, "<C-j>", '<Esc>/<++><CR>"_c4l', { buffer = args.buf, silent = true })
            vim.keymap.set("i", "]]", "<Plug>(vimtex-delim-close)", { buffer = args.buf, remap = true })

            local tex_abbrevs = {
              mk = [=[$$ <++><Esc>F$i]=],
              dm = [=[\[<CR><CR>\]<Up>]=],
              beg = [=[\begin{}<CR><++><CR>\end{<++>}<Esc>2k$i]=],
              ali = [=[\begin{align*}<CR><CR>\end{align*}<Up>]=],
              thm = [=[\begin{theorem}[<++>]<CR><++><CR>\end{theorem}<Esc>2k0f[a]=],
              defn = [=[\begin{definition}[<++>]<CR><++><CR>\end{definition}<Esc>2k0f[a]=],
              proof = [=[\begin{proof}<CR><CR>\end{proof}<Up>]=],
              frac = [=[\frac{}{<++>}<Esc>2F{a]=],
              sqrt = [=[\sqrt{}<Left>]=],
              lim = [=[\lim_{x \to <++>} <++><Esc>F_la]=],
              sum = [=[\sum_{i=1}^{<++>} <++><Esc>F_la]=],
              int = [=[\int_{}^{<++>} <++> \, d<++><Esc>F_la]=],
              pmat = [=[\begin{pmatrix}<CR> & <++> \\<CR><++> & <++><CR>\end{pmatrix}<Esc>2k0i]=],
              bmat = [=[\begin{bmatrix}<CR> & <++> \\<CR><++> & <++><CR>\end{bmatrix}<Esc>2k0i]=],
              tab = [=[\begin{center}<CR>\begin{tabular}{|c|c|}<CR>\hline<CR> & <++> \\ \hline<CR><++> & <++> \\ \hline<CR>\end{tabular}<CR>\end{center}<Esc>3k0i]=],
              RR = [=[\mathbb{R}]=],
              NN = [=[\mathbb{N}]=],
              ZZ = [=[\mathbb{Z}]=],
              QQ = [=[\mathbb{Q}]=],
              CC = [=[\mathbb{C}]=],
              ["->"] = [=[\to]=],
              ["=>"] = [=[\implies]=],
              ["<=>"] = [=[\iff]=],
              ["!="] = [=[\neq]=],
              ["<="] = [=[\leq]=],
              [">="] = [=[\geq]=],
            }

            for lhs, rhs in pairs(tex_abbrevs) do
              vim.keymap.set("ia", lhs, rhs, { buffer = args.buf })
            end
          end,
        })

        vim.api.nvim_create_autocmd("BufNewFile", {
          pattern = "*.tex",
          callback = function(args)
            vim.api.nvim_buf_set_lines(args.buf, 0, -1, false, {
              [=[\documentclass[11pt,a4paper]{article}]=],
              [=[\usepackage[utf8]{inputenc}]=],
              [=[\usepackage[T1]{fontenc}]=],
              [=[\usepackage[brazil]{babel}]=],
              [=[\usepackage{amsmath,amssymb,amsthm}]=],
              [=[\usepackage[margin=2.5cm]{geometry}]=],
              "",
              [=[\newtheorem{theorem}{Teorema}[section]]=],
              [=[\newtheorem{definition}[theorem]{Definição}]=],
              "",
              [=[\title{<++>}]=],
              [=[\author{Pedro Henrique Alves -- RA: 322814 \\ \small Universidade Estadual de Campinas (UNICAMP) -- <++>}]=],
              [=[\date{\today}]=],
              "",
              [=[\begin{document}]=],
              "",
              [=[\maketitle]=],
              "",
              [=[<++>]=],
              "",
              [=[\end{document}]=],
            })
            vim.api.nvim_win_set_cursor(0, { 1, 0 })
          end,
        })
      '';
    };
  };
}
