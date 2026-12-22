-- Directories ----------------------------------------------------------------

do
    local state_directory = vim.fn.stdpath("state")

    -- Undo history -----------------------------------------------------------
    local undo_directory = vim.fs.joinpath( state_directory, "undo")
    vim.fn.mkdir(undo_directory, "p")
    vim.opt.undodir = undo_directory
    vim.opt.undofile = true

    -- Backups ----------------------------------------------------------------
    local backup_directory = vim.fs.joinpath( state_directory, "backup")
    vim.fn.mkdir(backup_directory, "p")
    vim.opt.backupdir = backup_directory .. "//"
    vim.opt.backup = true

end

-- Options --------------------------------------------------------------------

vim.opt.termguicolors = true
vim.opt.jumpoptions:append("view")


-- Commands -------------------------------------------------------------------

vim.api.nvim_create_user_command("NeovimConfig", function()
    local config_dir = vim.fn.stdpath("config")
    local config_file = vim.fs.joinpath(config_dir, "init.lua")

    vim.cmd.tabnew(config_file)
    vim.cmd.tcd(config_dir)
end, {
    desc = "Open Neovim Configuration",
})


vim.api.nvim_create_user_command("Pop", function(opts)
    local input = ""
    if opts.range > 0 then
        local buf_lines = vim.api.nvim_buf_get_lines(0, opts.line1 - 1, opts.line2, false)
        input = table.concat(buf_lines, "\n") .. "\n"
    end
    local cmd = vim.fn.expandcmd(opts.args)
    local lines = vim.fn.systemlist(cmd, input)
    if #lines == 0 then lines = { "(sin salida)" } end
    local buf, win = vim.lsp.util.open_floating_preview(lines, "markdown", {
        border = "rounded",
        max_width = 80,
        max_height = 25,
        focus_id = "pop-cmd",
    })
    local close = function()
        if win and vim.api.nvim_win_is_valid(win) then
            vim.api.nvim_win_close(win, true)
        end
    end
    vim.keymap.set("n", "<Esc>", close, { buffer = buf, silent = true })
    vim.keymap.set("n", "q", close, { buffer = buf, silent = true })
end, { nargs = "+", range = true, complete = "shellcmd" })



-- Keymaps --------------------------------------------------------------------

vim.keymap.set(
    "n",
    "<leader>xe",
    "<cmd>NeovimConfig<cr>",
    {
        silent = true,
        desc = "Abrir configuración de Neovim",
    }
)

vim.keymap.set(
    "n",
    "<leader>ki",
    vim.diagnostic.open_float,
    {
        desc = "Show diagnostic details"
    }
)

vim.keymap.set(
    "n",
    "gd",
    function()
        local win = vim.api.nvim_get_current_win()
        local from = vim.fn.getpos(".")
        from[1] = vim.api.nvim_get_current_buf()
        local tagname = vim.fn.expand("<cword>")

        vim.lsp.buf.definition({
            on_list = function(options)
                local items = options.items
                if #items == 1 then
                    if not vim.api.nvim_win_is_valid(win) then
                        win = vim.api.nvim_get_current_win()
                    end

                    local item = items[1]
                    local bufnr = (item.bufnr and item.bufnr > 0)
                        and item.bufnr
                        or vim.fn.bufadd(item.filename)

                    vim.api.nvim_win_call(win, function()
                        vim.cmd("normal! m'")
                    end)
                    vim.fn.settagstack(win, {
                        items = { { tagname = tagname, from = from } },
                    }, "t")

                    vim.bo[bufnr].buflisted = true
                    vim.api.nvim_win_set_buf(win, bufnr)
                    vim.api.nvim_win_set_cursor(win, { item.lnum, math.max(item.col - 1, 0) })
                    vim.api.nvim_win_call(win, function()
                        vim.cmd.normal({ args = { "zvzt" .. vim.keycode("<C-y>") }, bang = true })
                    end)
                else
                    vim.fn.setqflist({}, " ", options)
                    vim.cmd("botright copen")
                end
            end,
        })
    end,
    {
        desc = "Go to definition"
    }
)
