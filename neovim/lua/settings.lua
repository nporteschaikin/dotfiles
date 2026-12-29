vim.opt.autoindent = true
vim.opt.autoread = true
vim.opt.background = 'dark'
vim.opt.backspace = 'indent,eol,start'
vim.opt.clipboard = 'unnamed'
vim.opt.expandtab = true
vim.opt.hidden = true
vim.opt.history = 1024
vim.opt.hlsearch = true
vim.opt.ignorecase = true
vim.opt.incsearch = true
vim.opt.list = true
vim.opt.listchars = 'tab:»·,trail:·'
vim.opt.number = true
vim.opt.ruler = true
vim.opt.scrolloff = 3
vim.opt.shiftwidth = 2
vim.opt.showcmd = true
vim.opt.smartcase = true
vim.opt.splitbelow = true
vim.opt.splitright = true
vim.opt.tabstop = 2
-- Use the terminal's own palette (Solarized Dark, set in iTerm), so Neovim
-- matches zsh. Neovim otherwise turns on 24-bit color, which solarized.vim
-- doesn't support.
vim.opt.termguicolors = false
vim.opt.ttimeoutlen = 10

vim.cmd('colorscheme solarized')

-- solarized.vim predates these groups. Neovim's defaults for them use the
-- bright ANSI colors, which are mostly grays in Solarized.
vim.api.nvim_set_hl(0, 'DiagnosticError', {ctermfg = 1}) -- red
vim.api.nvim_set_hl(0, 'DiagnosticWarn', {ctermfg = 3}) -- yellow
vim.api.nvim_set_hl(0, 'DiagnosticInfo', {ctermfg = 4}) -- blue
vim.api.nvim_set_hl(0, 'DiagnosticHint', {ctermfg = 6}) -- cyan
vim.api.nvim_set_hl(0, 'DiagnosticOk', {ctermfg = 2}) -- green
vim.api.nvim_set_hl(0, 'NormalFloat', {ctermfg = 12, ctermbg = 0})

vim.api.nvim_command('let g:ackprg = \'rg --vimgrep --no-heading\'')
vim.api.nvim_command('let NERDTreeShowHidden=1')

-- Show type errors and lint messages at the end of the line.
vim.diagnostic.config({virtual_text = true, severity_sort = true})

local bindings = require('bindings')

vim.api.nvim_create_autocmd('LspAttach', {
  callback = function(args)
    bindings.attach_lsp_bindings(args.buf)
  end,
})

-- Ruby type-checking. Sorbet runs from the project's own bundle, and only in
-- projects that have a `sorbet/config`.
vim.lsp.config('sorbet', {
  cmd = function(dispatchers, config)
    local cmd = { 'bundle', 'exec', 'srb', 'tc', '--lsp' }
    -- Without Watchman, Sorbet only sees changes made in Neovim.
    if vim.fn.executable('watchman') == 0 then
      table.insert(cmd, '--disable-watchman')
    else
      -- Sorbet only listens to folders that Watchman already watches.
      vim.system({ 'watchman', 'watch', config.root_dir }):wait(5000)
    end
    -- `sorbet/config` and `.ruby-version` are relative to the project root.
    return vim.lsp.rpc.start(cmd, dispatchers, { cwd = config.root_dir })
  end,
  on_attach = function(client, bufnr)
    vim.keymap.set('n', 'gd', function()
      require('ruby_definition')(client, bufnr)
    end, { buffer = bufnr, silent = true })
  end,
  root_dir = function(bufnr, on_dir)
    local root = vim.fs.root(bufnr, 'sorbet/config')
    if root then on_dir(vim.fs.dirname(root)) end
  end,
  workspace_required = true,
})

-- Only run Flow in projects that have a `.flowconfig`.
vim.lsp.config('flow', { workspace_required = true })

vim.lsp.config('*', {
  flags = {
    debounce_text_changes = 150,
  }
})
vim.lsp.enable({ 'eslint', 'flow', 'sorbet' })

-- lualine's own Solarized theme, with its hex colors swapped for the terminal
-- palette's matching ANSI colors.
local ansi = {
  ['#073642'] = 0,  ['#dc322f'] = 1,  ['#859900'] = 2,  ['#b58900'] = 3,
  ['#268bd2'] = 4,  ['#d33682'] = 5,  ['#2aa198'] = 6,  ['#eee8d5'] = 7,
  ['#002b36'] = 8,  ['#cb4b16'] = 9,  ['#586e75'] = 10, ['#657b83'] = 11,
  ['#839496'] = 12, ['#6c71c4'] = 13, ['#93a1a1'] = 14, ['#fdf6e3'] = 15,
}
local lualine_theme = vim.deepcopy(require('lualine.themes.solarized_dark'))
for _, mode in pairs(lualine_theme) do
  for _, section in pairs(mode) do
    section.fg = ansi[section.fg] or section.fg
    section.bg = ansi[section.bg] or section.bg
  end
end

require('lualine').setup {
  options = {
    theme = lualine_theme,
    -- SF Mono has no Nerd Font icons or Powerline arrows.
    icons_enabled = false,
    section_separators = '',
    component_separators = '│',
  }
}
