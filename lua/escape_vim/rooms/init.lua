-- Rooms in play order. Each room teaches one beginner skill and (except the door) hides one letter.
--
-- Room fields:
--   id, title, par (keystroke par, informational), narration (markup lines), hints (3, gentle → explicit)
--   letter = { pos = <position in the word>, enc = <rot13 letter> }, reveal = <flavour line shown on solve>
--   build(ctx)  creates the room's buffers and autocmds (see new_ctx in escape_vim/init.lua)
return {
  require('escape_vim.rooms.cell'),
  require('escape_vim.rooms.scribe'),
  require('escape_vim.rooms.archive'),
  require('escape_vim.rooms.storeroom'),
  require('escape_vim.rooms.workshop'),
  require('escape_vim.rooms.window'),
  require('escape_vim.rooms.door'),
}
