return {
    {
        "hrsh7th/nvim-cmp",
        dependencies = {
            "hrsh7th/cmp-nvim-lsp",
        },
        description = "Completion engine for Neovim",
        config = function()
            local cmp = require("cmp")
            local cmp_lsp = require("cmp_nvim_lsp")

            vim.lsp.config("*", {
                capabilities = cmp_lsp.default_capabilities(),
            })

            cmp.setup({
                mapping = cmp.mapping.preset.insert({
                    ["<C-n>"] = cmp.mapping.select_next_item(),
                    ["<C-p>"] = cmp.mapping.select_prev_item(),
                    ["<Enter>"] = cmp.mapping.confirm({ select = false }),
                    ["<C-Space>"] = cmp.mapping.complete(),
                    ["<C-e>"] = cmp.mapping.abort(),
                }),

                formatting = {
                    -- fields = {"abbr"},
                },

                sources = {
                    {
                        name = "lazydev",
                        group_index = 0,
                    },
                    { 
                        name = "nvim_lsp",
                        entry_filter = function(entry)
                            return not entry.completion_item.label:match("^__")
                        end,
                    },
                    {
                        name = "codeium",
                    },
                },
            })
        end,
    },
}
