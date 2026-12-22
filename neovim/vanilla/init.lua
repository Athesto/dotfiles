local M = {}

-- Main -----------------------------------------------------------------------
function M.main()
    M.load_vimrc()
end

-- Funcitons ------------------------------------------------------------------
function M.load_vimrc()
    vim.opt.runtimepath:prepend("~/.vim")
    vim.opt.runtimepath:append("~/.vim/after")
    vim.opt.packpath = vim.opt.runtimepath:get()
    vim.cmd.source(vim.fn.expand("~/.vimrc"))
end

-- Entry point ----------------------------------------------------------------

M.main()
