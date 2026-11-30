# Escape Vim

An escape room inside Neovim for Vim beginners. You are locked in the editor. `:q`, `:q!`, `:wq`, `ZZ`,
`:qa!` and their friends have all been "removed from this prison", and each attempt is counted.
Six rooms each teach one core Vim skill and hide one letter of a word of power. Collect all six letters,
speak the word at the last door, and Neovim finally lets you go. Your terminal then prints a
**certificate**: your time, hints used, keystrokes per room against par, and how many times you
tried to quit.

## How to run

### 1. Install Neovim (0.10 or newer)

Escape Vim needs **Neovim 0.10 or newer**. It was built and tested on 0.12.6. Plain Vim won't work,
because the game is written in Neovim's Lua API.

**macOS** with [Homebrew](https://brew.sh):

```sh
brew install neovim
```

**Linux**: Homebrew works here too (`brew install neovim`). Without it, use the official
pre-built archive (x86_64; on ARM replace `x86_64` with `arm64`):

```sh
curl -LO https://github.com/neovim/neovim/releases/latest/download/nvim-linux-x86_64.tar.gz
sudo rm -rf /opt/nvim-linux-x86_64
sudo tar -C /opt -xzf nvim-linux-x86_64.tar.gz
```

Then add this line to your shell config (`~/.bashrc`, `~/.zshrc`, …) and open a new terminal:

```sh
export PATH="$PATH:/opt/nvim-linux-x86_64/bin"
```

Your distribution's own package (`sudo apt install neovim`, `dnf`, `pacman`, …) also works if it's
recent enough, but some distributions (Debian and Ubuntu in particular) ship versions older than
0.10. Check the version in step 2.

**Windows**: the easiest route is [WSL](https://learn.microsoft.com/windows/wsl/install). Open your
WSL terminal and follow the Linux steps above. To run on Windows itself, install Neovim with
`winget install Neovim.Neovim` (or `scoop bucket add main` then `scoop install neovim`) and use
the "without the launcher" command in step 4.

Other systems and options: see Neovim's
[installation guide](https://github.com/neovim/neovim/blob/master/INSTALL.md).

### 2. Check the version

```sh
nvim --version
```

The first line should say `NVIM v0.10` or higher. If it shows an older version, install a newer
one with one of the options above.

### 3. Get the game

Clone the repository, or copy or unzip this folder anywhere you like, then open a terminal in it:

```sh
git clone <repo-url> escape-vim
cd escape-vim
```

Use a terminal window of at least 80×24 characters with a UTF-8 font (any modern terminal on
macOS or Linux is fine). The rooms use box-drawing characters.

### 4. Start it

```sh
bin/escape-vim            # get locked in (progress is saved, run again to resume)
bin/escape-vim --reset    # wipe progress for the next player
bin/escape-vim --help     # where progress is stored, and the options
```

If you get `permission denied`, make the launcher executable once with `chmod +x bin/escape-vim`.

**Without the launcher** (Windows without WSL, or if you don't have bash), start Neovim on the
game's own config from inside the folder:

```sh
nvim --clean -u init.lua
```

This is the same game, but nothing drags you back in if you force your way out, and the
certificate is shown inside Neovim instead of being printed in the terminal. Wipe progress with
`:EscapeVim reset`. I haven't tested this on native Windows; WSL is the safer bet there.

## Playing

The launcher runs Neovim with `--clean`, so your own config and plugins can't help you (or get in
the way). If you force your way out, for example by killing the process or by finding a `:qa!`
trick the jail doesn't recognise, the launcher drags you straight back into the same room and
records it as a brute-force exit.

In-game commands:

| Command    | What it does                                             |
|------------|----------------------------------------------------------|
| `:Hint`    | Next hint for the current room (3 per room, counted)     |
| `:Journal` | Letters found so far                                     |
| `:Reset`   | Put the current room back the way it was                 |
| `:Room`    | Rebuild the windows if you closed or rearranged them     |
| `:help`    | Allowed and encouraged. `:q` closes help windows normally |

## The rooms

| # | Room              | Skill                                        |
|---|-------------------|----------------------------------------------|
| 1 | The Cell          | `h j k l` and counts: walk a maze            |
| 2 | The Scribe's Desk | Insert mode: `i a A o <Esc>`, `x`, `u`        |
| 3 | The Archive       | Jumping around: `:120`, `/search`, `n`, `G`, `gg` |
| 4 | The Storeroom     | Words and lines: `w b dw cw dd yy p`          |
| 5 | The Workshop      | Text objects and repeat: `ci" di( ciw .`     |
| 6 | The Barred Window | Visual mode: `V` and `<C-v>` block selections |
| 7 | The Last Door     | Speak the word                               |

Rooms 2, 4 and 5 show your text next to a read-only target in diff mode, so the highlighted parts
are exactly what still needs fixing. Each room shows a short cheat sheet of the keys it needs.

## Running it for a group

- Each player needs Neovim and a copy of this folder (see [How to run](#how-to-run)). Have everyone
  run `nvim --version` before the event; an old Neovim from a Linux package manager is the most
  common snag.
- Run `bin/escape-vim --reset` between players on a shared machine.
- Progress and the certificate are stored in `~/.local/state/escape-vim/` (or
  `$XDG_STATE_HOME/escape-vim`). Set `ESCAPE_VIM_STATE_DIR` to put them elsewhere. The certificate
  is `certificate.txt` there, handy for comparing scores.
- Emergency exit (organisers only): press Ctrl-C during the "The door slams shut" message, or just
  close the terminal. Progress is kept.
- The jail is a game, not a sandbox: `:!` and `:terminal` still work, and the code is readable.
  Letters are lightly encoded and the final word is only stored as a hash, so a quick peek at the
  source won't spoil it.

## As a plugin

You can also install it with a plugin manager and start it inside your own Neovim with
`:EscapeVim` (`:EscapeVim reset` wipes progress). For example, with lazy.nvim:

```lua
{ dir = '~/path/to/escape-vim', cmd = 'EscapeVim' }
```

This mode is best effort: your plugins (autopairs, completion, custom `<CR>` mappings) can change
what keystrokes do, and nothing drags you back in after a forced exit. After escaping, the game
asks Neovim to quit, with a confirmation prompt if you have unsaved files. Use the launcher for
the real experience.

## Development

```sh
tests/run.sh
```

This plays the whole game headlessly, typing the intended solutions with `nvim_input`, and checks
that every room solves and the jail blocks the usual escape attempts. It also checks that `:help`
still works and that `:Exeunt` only opens the door once all six letters are found.

Layout:

```
bin/escape-vim               launcher and relaunch loop
init.lua                     entry point used by the launcher
plugin/escape-vim.lua        :EscapeVim command
lua/escape_vim/init.lua      game flow, layout, commands, certificate
lua/escape_vim/jail.lua      quit interception and taunts
lua/escape_vim/ui.lua        popups, narration markup, highlights
lua/escape_vim/state.lua     progress and stats (JSON)
lua/escape_vim/rooms/        one file per room; rooms/init.lua sets the order
```

To add a room, create a file in `lua/escape_vim/rooms/` (see the comment in `rooms/init.lua` for
the fields) and list it there. `rooms/kinds.lua` has a helper for "make yours match the target"
rooms.

<details>
<summary>Spoilers: solutions</summary>

- The Cell: `6l 2j 6h 2j 18l 2j 18h 2j 24l 2k 4h 4k 12h 2k 14l 4j 4l 4j 5l`
- The Scribe's Desk: insert `a ` before "typo", `x` one "n" of "Nothinng", `i at me` before the last
  ".", `A.` on Day 4, `o` then "Day 6. o opens a new line."
- The Archive: `:120`, `/moth`, `n`, `n`, `G`, `gg`
- The Storeroom: `dw` on the second "rubber", `dd` the cobweb, `yyp` the candle, `cwgolden` on
  "blue", `ddp` on the map line
- The Workshop: `ci"open` then `j.` `j.`, `ci"me`, `di(`, `ciwspin` then `w.w.w.`
- The Barred Window: `Vd` on the plank, then four times `f|` `<C-v>` `G` `d` from the top line
- The word is EXEUNT ("they all leave"); type `:Exeunt` at the last door.

</details>
