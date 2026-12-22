function! Main()
    call Settings()
    call Filetypes()
    call Mappings()
    call Explorer()
    call Commands()
endfunction


" Global settings ------------------------------------------------------------------------

function! Settings()
    syntax on                       " Enable syntax highlighting
    set colorcolumn=91              " Mark the 90-character limit
    set cursorline                  " Highlight the current line
    set mouse=a                     " Enable mouse support
    set nowrap                      " Keep long lines on one screen line
    set showcmd                     " Show incomplete commands

    if !has('nvim')
        call VimDirectories()
        call TerminalSettings()
    endif

    set backup                      " Keep a backup of saved files
    set undofile                    " Persist undo history
    set number                      " column number
    colorscheme habamax             " Use the built-in theme
endfunction


" Global mappings ------------------------------------------------------------------------

function! Mappings()
    let mapleader = ' '                     " Use space as the leader key
    nnoremap <silent> <leader><Esc> :nohlsearch<CR>| " Clear search highlighting
    nnoremap <leader>a ggVG|                " Select the entire buffer
    nnoremap <silent> <leader>$ :call FillToColumn()<CR>| " Fill to column 90
    nnoremap <silent> [f :call NavigateFunction(-1)<CR>| " Previous function
    nnoremap <silent> ]f :call NavigateFunction(1)<CR>|  " Next function
    nnoremap <silent> <leader>q :quit<CR>|  " Close the current window
    nnoremap <silent> <leader>w :write<CR>| " Save the current file
    nnoremap gp `[v`]|                  " Select the last changed text
    vnoremap <silent> <leader>y :<C-u>call YankToClipboard()<CR>| " Copy selection

    " Readline-style command-line navigation
    cnoremap <C-A> <Home>|                " Move to the beginning
    cnoremap <C-B> <Left>|                " Move back one character
    cnoremap <C-F> <Right>|               " Move forward one character
    cnoremap <C-D> <Right><BS>|           " Delete the next character
    cnoremap <Esc><BS> <C-W>|             " Delete the previous word
    cnoremap <Esc>b <S-Left>|             " Move back one word
    cnoremap <Esc>f <S-Right>|            " Move forward one word
    cnoremap <Esc>d <S-Right><Right><C-W>| " Delete the next word
endfunction


" Built-in commands ----------------------------------------------------------------------

function! Commands()
    command! VimConfig call OpenVimConfig()
endfunction

function! OpenVimConfig() abort
    if empty($MYVIMRC) || !filereadable($MYVIMRC)
        echoerr 'No readable Vim configuration found'
        return
    endif
    execute 'tabedit ' . fnameescape($MYVIMRC)
endfunction

function! FunctionPattern() abort
    let patterns = {
                \ 'c': '^\s*\(\i\+\_[ \t\*]\+\)\+\i\+\_s*(\_[^)]*)\_s*{',
                \ 'sh': '^\(function\s\+\)\=[A-Za-z_][A-Za-z0-9_-]*\s*()',
                \ 'vim': '^\s*fun\%[ction]!\=\s\+',
                \ 'python': '^\s*\(async\s\+\)\=def\s\+\|^\s*class\s\+',
                \ 'lua': '^\s*\(local\s\+\)\=function\s\+',
                \ 'ps1': '^\s*function\s\+',
                \ 'tmux': '^#\s*[=-]\{2,}',
                \ }
    let patterns.cpp = patterns.c
    let patterns.bash = patterns.sh
    let default = '^\s*\(\(local\s\+\)\=function\s\+\|def\s\+\)'
    return get(patterns, &filetype, default)
endfunction

function! NavigateFunction(direction) abort
    let flags = a:direction < 0 ? 'bW' : 'W'
    if search(FunctionPattern(), flags) > 0
        normal! zt
        execute "normal! \<C-y>"
    endif
endfunction

function! FillToColumn() abort
    let character = matchstr(getline('.'), '\%' . col('.') . 'c.')
    if empty(character) || strdisplaywidth(character) != 1
        echoerr 'Select a single-width character'
        return
    endif
    let remaining = 91 - virtcol('$')
    if remaining > 0
        call setline('.', getline('.') . repeat(character, remaining))
    endif
endfunction

" Terminal settings ----------------------------------------------------------------------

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

" Explorer settings ----------------------------------------------------------------------

function! Explorer()
    if !has('nvim')
        let g:netrw_liststyle = 3   " Show files as a tree
        let g:netrw_banner = 0      " Hide the help banner
        let g:netrw_winsize = 30    " Use 30% of the screen width
        nnoremap <silent> <leader>e :Lex<CR>| " Open the file explorer

        augroup VanillaNetrw
            autocmd!
            autocmd FileType netrw setlocal nonumber norelativenumber
            autocmd FileType netrw nmap <buffer> o <CR>
        augroup END
    endif
endfunction


" Filetype settings ----------------------------------------------------------------------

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


" Clipboard ------------------------------------------------------------------------------

function! YankToClipboard() abort
    if has('mac') && executable('pbcopy')
        let command = 'pbcopy'
    elseif executable('clip.exe')
        let command = 'clip.exe'
    elseif !empty($WAYLAND_DISPLAY) && executable('wl-copy')
        let command = 'wl-copy'
    elseif !empty($DISPLAY) && executable('xclip')
        let command = 'xclip -selection clipboard'
    elseif !empty($DISPLAY) && executable('xsel')
        let command = 'xsel --clipboard --input'
    else
        echoerr 'No supported clipboard program found'
        return
    endif

    let saved_register = getreginfo('z')
    try
        normal! gv"zy
        let text = getreg('z')
    finally
        call setreg('z', saved_register)
    endtry

    call system(command, text)
    if v:shell_error
        echoerr 'Clipboard command failed'
        return
    endif
    if !empty($TMUX) && executable('tmux')
        call system('tmux load-buffer -', text)
        if v:shell_error
            echohl WarningMsg | echomsg 'Could not update tmux buffer' | echohl None
        endif
    endif
endfunction


" Vim directories ------------------------------------------------------------------------

function! VimDirectories()
    " Keep persistent files separate from Neovim's
    call mkdir(expand('~/.vim/undodir'), 'p')
    call mkdir(expand('~/.vim/backupdir'), 'p')
    call mkdir(expand('~/.vim/swapfiles'), 'p')
    set undodir=~/.vim/undodir
    set backupdir=~/.vim/backupdir//
    set directory=~/.vim/swapfiles//
endfunction

" Entry point ----------------------------------------------------------------------------
call Main()
