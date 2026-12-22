function! Main()
    call Settings()
    call Filetypes()
    call Mappings()
    call Explorer()
endfunction

" Global settings -----------------------------------------------------------

function! Settings()
    syntax on                       " Enable syntax highlighting

    if !has('nvim')
        call VimDirectories()
        call TerminalSettings()
    endif

    set backup                      " Keep a backup of saved files
    set undofile                    " Persist undo history
    set number                      " column number
    colorscheme habamax             " Use the built-in theme
endfunction

" Vim directories -----------------------------------------------------------

function! VimDirectories()
    " Keep persistent files separate from Neovim's
    call mkdir(expand('~/.vim/undodir'), 'p')
    call mkdir(expand('~/.vim/backupdir'), 'p')
    call mkdir(expand('~/.vim/swapfiles'), 'p')
    set undodir=~/.vim/undodir
    set backupdir=~/.vim/backupdir//
    set directory=~/.vim/swapfiles//
endfunction

" Terminal settings ---------------------------------------------------------

function! TerminalSettings()
    call BracketedPaste()
    call TerminalColors()

    if has('win32')
        set t_u7=                   " Avoid cursor query issues on Windows
    endif
endfunction

function! BracketedPaste()
    let &t_BE = "\<Esc>[?2004h"   " Enable bracketed paste
    let &t_BD = "\<Esc>[?2004l"   " Disable bracketed paste
    let &t_PS = "\<Esc>[200~"     " Start of pasted text
    let &t_PE = "\<Esc>[201~"     " End of pasted text
endfunction

function! TerminalColors()
    if exists('+termguicolors')
        set termguicolors           " Enable true color
        let &t_8f = "\<Esc>[38;2;%lu;%lu;%lum" " Foreground color
        let &t_8b = "\<Esc>[48;2;%lu;%lu;%lum" " Background color
    endif
endfunction

" Explorer settings ---------------------------------------------------------

function! Explorer()
    if !has('nvim')
        let g:netrw_liststyle = 3   " Show files as a tree
        let g:netrw_banner = 0      " Hide the help banner
        let g:netrw_winsize = 30    " Use 30% of the screen width
        nnoremap <silent> <leader>e :Lex<CR>| " Open the file explorer

        augroup VanillaNetrw
            autocmd!
            autocmd FileType netrw setlocal nonumber norelativenumber
        augroup END
    endif
endfunction

" Filetype settings ---------------------------------------------------------

function! Filetypes()
    filetype plugin indent on       " Enable filetype plugins and indentation

    augroup VanillaFiletypes
        autocmd!
        " Use two spaces for web and data files
        autocmd FileType html,css,javascript,javascriptreact,typescript,typescriptreact
                    \ setlocal expandtab shiftwidth=2 tabstop=2 softtabstop=2
        autocmd FileType json,jsonc,yaml,markdown
                    \ setlocal expandtab shiftwidth=2 tabstop=2 softtabstop=2
        " Use four spaces for scripts
        autocmd FileType python,lua,sh,bash,zsh
                    \ setlocal expandtab shiftwidth=4 tabstop=4 softtabstop=4
    augroup END
endfunction

" Global mappings -----------------------------------------------------------

function! Mappings()
    let mapleader = ' '                     " Use space as the leader key
    nnoremap <silent> <leader>q :quit<CR>|  " Close the current window
    nnoremap <silent> <leader>w :write<CR>| " Save the current file
endfunction

" Entry point
call Main()
