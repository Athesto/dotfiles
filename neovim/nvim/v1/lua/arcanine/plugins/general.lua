
return {
    -- Codeium / Windsurf -----------------------------------------------------
    {
        "Exafunction/windsurf.nvim",
        description = "AI-powered code completion for Neovim",
        dependencies = {
            "nvim-lua/plenary.nvim",
            "hrsh7th/nvim-cmp",
        },
        cond = false,
        config = function()require("codeium").setup({
            enable_cmp_source = false,
            virtual_text = {
                enabled = true,
                key_bindings = {
                    accept = "<c-l>",
                    next = "<c-;>",
                    prev = "<c-,>",
                    dismiss = "<c-x>"
                }
            },
        }) end
    },
    -- Mini -------------------------------------------------------------------
    {
        'nvim-mini/mini.nvim', version = false
    },
    -- Gemini-autocomplete ----------------------------------------------------
    {
        'flyingshutter/gemini-autocomplete.nvim',
        config = function()
            local gemini = require 'gemini-autocomplete'
            gemini.setup {
                general = { make_statusline = require('gemini-autocomplete.external').make_mini_statusline },
                model = {
                    model_id = 'gemini-3.5-flash-lite',
                },
                -- I like to have it disabled on startup and manually activate when needed (free tier user, quota matters)
                completion = {
                    enabled = false,
                    insert_result_key = "<C-l>"
                },
            }

            require('gemini-autocomplete.external').make_mini_statusline() -- show gemini in statusline and indicate (en/dis)abled


            -- vim.keymap.set('n', '<leader>gl', gemini., { desc = '[G]emini [T]oggle Autocompletion' })
            vim.keymap.set('n', '<leader>gt', gemini.toggle_enabled, { desc = '[G]emini [T]oggle Autocompletion' })
            vim.keymap.set('n', '<leader>gg', gemini.add_gitfiles, { desc = '[G]emini add [G]itfiles' })
            vim.keymap.set('n', '<leader>ge', gemini.edit_context, { desc = '[G]emini [E]dit Context' })
            vim.keymap.set('n', '<leader>gp', gemini.prompt_code, { desc = '[G]emini [P]rompt Code' })
            vim.keymap.set('n', '<leader>gc', gemini.clear_context, { desc = '[G]emini [C]lear Context' })
            vim.keymap.set('n', '<leader>gm', gemini.choose_model, { desc = '[G]emini Choose [M]odel' })
        end,
    },
    -- END --------------------------------------------------------------------
}
