-- Configure Rust language server

local function code_action() vim.cmd.RustLsp('codeAction') end

-- Cargo scripts and the manifests of regular projects opened in this session.
-- rust-analyzer loads a script as a project only when it is listed in
-- `linkedProjects`, and it stops discovering regular projects once that setting
-- is non-empty, so both are collected here and linked from the first script on.
local linked_projects = {}
local has_cargo_script = false
-- Workspace root by crate directory. A custom `root_dir` has to run
-- `cargo metadata` synchronously, so it runs once per crate.
local workspace_roots = {}
local logfile = vim.fn.tempname() .. '-rust-analyzer.log'

-- Cargo scripts are a nightly feature, so a server started for one runs the
-- nightly toolchain. Any other server runs the toolchain rustup resolves.
local function cmd()
    if has_cargo_script then
        return { 'rust-analyzer', '+nightly', '--log-file', logfile }
    end
    return { 'rust-analyzer', '--log-file', logfile }
end

local function root_dir(filename, default)
    local readable = vim.fn.filereadable(filename) == 1
    local first_line = readable and vim.fn.readfile(filename, '', 1)[1] or ''
    local root, project
    -- A script starts with a shebang that runs cargo, or with a frontmatter fence.
    if first_line:match('^#!/.*cargo') or first_line:match('^%-%-%-') then
        has_cargo_script = true
        root, project = vim.fs.dirname(filename), filename
    else
        local crate = vim.fs.root(filename, { 'Cargo.toml', 'rust-project.json' })
        if not crate then
            return nil
        end
        root = workspace_roots[crate] or default(filename)
        if not root then
            return nil
        end
        workspace_roots[crate] = root
        project = vim.fs.joinpath(root, 'Cargo.toml')
        if not vim.uv.fs_stat(project) then
            project = vim.fs.joinpath(root, 'rust-project.json')
        end
    end
    if not vim.list_contains(linked_projects, project) then
        table.insert(linked_projects, project)
    end
    return root
end

-- rustaceanvim's default settings, overridden by the project's local settings
-- file (`.vscode/settings.json` or `codesettings.json`), plus the linked
-- projects.
local function settings(project_root, default_settings)
    local server = require('rustaceanvim.config.server')
    local opts = { default_settings = default_settings }
    local result = server.load_rust_analyzer_settings(project_root, opts)
    local codesettings = require('codesettings')
    result = codesettings.with_local_settings('rust-analyzer', { settings = result }).settings
    if has_cargo_script then
        result['rust-analyzer'].linkedProjects = vim.deepcopy(linked_projects)
    end
    return result
end

local function on_attach(client, bufnr)
    local map = function(mode, lhs, rhs, desc)
        local opts = { buffer = bufnr, desc = 'RustLsp: ' .. desc }
        vim.keymap.set(mode, lhs, rhs, opts)
    end
    map('n', '<Leader>.', code_action, 'codeAction')

    -- A client that was already running does not know this buffer's project yet.
    local rust_analyzer = client.settings['rust-analyzer']
    if has_cargo_script and not vim.deep_equal(rust_analyzer.linkedProjects, linked_projects) then
        rust_analyzer.linkedProjects = vim.deepcopy(linked_projects)
        client:notify('workspace/didChangeConfiguration', { settings = client.settings })
    end
end

local rust_analyzer_settings = {
    completion = {
        callable = {
            snippets = 'add_parentheses',
        },
    },
    imports = {
        granularity = {
            enforce = true,
        },
    },
}

-- rustaceanvim is a filetype plugin: it activates itself on rust buffers, so it
-- must be a *start* plugin (sourced eagerly by `vim.pack.add`) rather than
-- lazy-loaded on `ft`. It is configured via `vim.g.rustaceanvim`, which it reads
-- the first time a rust buffer starts the LSP, so setting it in `before` (at
-- startup) is in time.
return {
    pack = {
        src = { github = 'mrcjkb/rustaceanvim' },
        version = vim.version.range('^9'),
    },

    spec = {
        'rustaceanvim',

        lazy = false,

        before = function()
            ---@module 'rustaceanvim'
            ---@type rustaceanvim.Config
            vim.g.rustaceanvim = {
                ---@type rustaceanvim.lsp.ClientConfig
                server = {
                    cmd = cmd,
                    logfile = logfile,
                    root_dir = root_dir,
                    settings = settings,
                    on_attach = on_attach,
                    default_settings = {
                        ['rust-analyzer'] = rust_analyzer_settings,
                    },
                },
            }
        end,
    },
}
