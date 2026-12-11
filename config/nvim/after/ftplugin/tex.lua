vim.opt_local.conceallevel = 2
vim.opt_local.spell = true
vim.opt_local.spelllang = "pt_br,en"

-- Jump to next <++> placeholder in insert mode without colliding with <C-j> window nav in normal mode.
vim.keymap.set("i", "<C-j>", '<Esc>/<++><CR>"_c4l', { buffer = true, silent = true })
vim.keymap.set("n", "<leader>j", '/<++><CR>"_c4l', { buffer = true, silent = true })
vim.keymap.set("i", "]]", "<Plug>(vimtex-delim-close)", { buffer = true, remap = true })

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
  vim.keymap.set("ia", lhs, rhs, { buffer = true })
end

-- On-demand article skeleton (:TexSkeleton) so \input{} subfiles aren't polluted.
vim.api.nvim_buf_create_user_command(0, "TexSkeleton", function()
  vim.api.nvim_buf_set_lines(0, 0, -1, false, {
    [=[\documentclass[11pt,a4paper]{article}]=],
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
end, { desc = "Insert UNICAMP LaTeX article skeleton" })
