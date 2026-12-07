-- Project-local language server settings

-- codesettings.nvim is only used through its API, which the language server
-- configs `require` when a server starts. It is a *start* plugin so that the
-- API is on the runtimepath by then, along with its `:Codesettings` command and
-- its filetype plugins.
return {
    pack = {
        src = { github = 'mrjones2014/codesettings.nvim' },
    },

    spec = {
        'codesettings.nvim',

        lazy = false,
    },
}
