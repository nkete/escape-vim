-- Entry point used by bin/escape-vim:  nvim --clean -u init.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h')
vim.opt.runtimepath:prepend(root)
require('escape_vim').start({ launcher = vim.env.ESCAPE_VIM_LAUNCHER == '1' })
