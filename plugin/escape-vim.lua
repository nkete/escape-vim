if vim.g.loaded_escape_vim then
  return
end
vim.g.loaded_escape_vim = true

vim.api.nvim_create_user_command('EscapeVim', function(o)
  if o.args == 'reset' then
    require('escape_vim').reset()
  else
    require('escape_vim').start()
  end
end, {
  nargs = '?',
  complete = function()
    return { 'reset' }
  end,
  desc = 'Get locked inside Vim. Good luck getting out.',
})
