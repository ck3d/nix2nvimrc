Nix2NVimRc is a set of
[Nix](https://nixos.org/manual/nix/stable/) functions and Nixpkgs module specification
to generate a [Neovim](https://neovim.io/) configuration (nvimrc)
from a given module configuration.

The module provides options to configure following items:

| Neovim configuration item | Nix2NVimRC module option | used Neovim Lua API |
|---|---|---|
| Neovim [option](https://neovim.io/doc/user/options.html) | `opts.<name> = <value>` | `vim.opt['<name>'] = <value>`|
| Neovim keymap (see also helper function `toKeymap`)| `keymaps[]` | [`vim.keymap.set()`](https://neovim.io/doc/user/lua.html#vim.keymap.set()) |
| Neovim global variable | `vars.<name> = <value>` | `vim.api.nvim_set_var(<name>, <value>)` |
| Neovim [LSP](https://neovim.io/doc/user/lsp.html) | `lsp.` | [`vim.lsp.config()`](https://neovim.io/doc/user/lsp.html#vim.lsp.config()), [`vim.lsp.enable()`](https://neovim.io/doc/user/lsp.html#vim.lsp.enable()), [`LspAttach`](https://neovim.io/doc/user/lsp.html#LspAttach) |
| Lua plugin setup | `setup.` |`require('...').setup()`|
| Vim expression or file | `vim[]` | `vim.cmd()` |
| Lua expression or file | `lua[]` | expressions: inlined, files: `assert(loadfile(...))()` |
| Vim plugin as Nix package | `plugins[]` | handled similar to `nixpkgs.vimUtils.packDir` |

Values passed to Lua options are serialized using `nixpkgs.lib.generators.toLua`.
Use `nix2nvimrc.luaExpr` (or `lib.generators.mkLuaInline`) to embed raw Lua expressions, and `nix2nvimrc.luaFile` to load and evaluate a Lua file via `assert(loadfile(...))()`.
The argument of `luaExpr` is wrapped in parentheses, so it must be exactly one Lua expression, yields only its first value, and must not end with a `--` comment.
A plain Nix path within such a value is handled like `nix2nvimrc.luaFile`: the file is loaded and evaluated by Neovim at runtime.

## Example

The file `./example-config.nix` contains a minimalistic example configuration.
To generate and use this configuration, execute following steps:

```sh
nix-build -E 'with import <nixpkgs> { }; writeText "init.lua" ((import ./.).toRc pkgs ./example-config.nix)'
nvim -u NORC --cmd "luafile ./result"
```

To see a more sophisticated example, go to repository [ck3d-nvim-configs](https://github.com/ck3d/ck3d-nvim-configs).

## Design Goals

1. Output only Lua code for NVim
2. Keep dependency to `nixpkgs` as small as possible:
   - `lib.`: `optional`, `optionals`, `evalModules`, `types`, `mkOption`, `mapAttrsToList`, `filterAttrs`, `getName`, `toposort`, `generators.toLua`, and `generators.mkLuaInline`
   - `pkgs.`: `linkFarm`
3. No Nix Flake

## Alternative Projects

- [nixvim](https://github.com/nix-community/nixvim)
- [nix2vim](https://github.com/gytis-ivaskevicius/nix2vim)
