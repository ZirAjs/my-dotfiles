-- Minimal Neovim config entrypoint.

if vim.env.SSH_CONNECTION then
  vim.g.clipboard = "osc52"
end

vim.opt.clipboard = "unnamedplus"

local current_version = vim.version()
local config_dir = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h")

if current_version.major == 0 and current_version.minor == 11 then
  local compat_dir = config_dir .. "/compat/nvim-0.11"

  dofile(compat_dir .. "/init.lua")
  return
end

-- This config supports Neovim 0.12 and 0.13.
local supported_version = current_version.major == 0
  and (current_version.minor == 12 or current_version.minor == 13)

if not supported_version then
  error(
    string.format(
      "This config requires Neovim v0.12.x or v0.13.x, but current version is v%d.%d.%d",
      current_version.major,
      current_version.minor,
      current_version.patch
    )
  )
end

vim.g.mapleader = " "
vim.g.maplocalleader = " "

vim.opt.runtimepath:prepend(config_dir)
vim.opt.packpath:prepend(config_dir)

require("config.options")
require("config.keymaps")

local plugins_ready = require("config.lazy")
if plugins_ready then
  require("config.lsp")
end
