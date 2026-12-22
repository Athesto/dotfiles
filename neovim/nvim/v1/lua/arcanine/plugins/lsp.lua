return {
    {
        "mason-org/mason.nvim",
        description = "Manage LSP servers, linters, formatters, and development tools",
        opts = {},
    },
    {
        "neovim/nvim-lspconfig",
        dependencies = { "mason-org/mason.nvim" },
        description = "LSP server configurations for Neovim",
        config = function()
            vim.lsp.enable("pyright")
            vim.lsp.enable("bashls")
            vim.lsp.enable("lua_ls")
        end,
    },
    {
        "folke/lazydev.nvim",
        ft = "lua",
        description = "lazydev.nvim is a plugin that properly configures LuaLS",
        opts = {
            library = {
                { path = "${3rd}/luv/library", words = { "vim%.uv" } },
            },
        },
    },

}
