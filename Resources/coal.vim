set nocompatible
if empty($COAL_DATA) | let $COAL_DATA = expand('~/.local/share/coal') | endif
let mapleader = ' '
set encoding=utf-8 termguicolors background=dark
set shortmess+=Ic
set hidden autoread undofile noshowmode noruler noshowcmd
set laststatus=2 number numberwidth=4 norelativenumber signcolumn=number
set list listchars=tab:│\ ,trail:·,extends:›,precedes:‹
set showtabline=2
set scrolloff=5 nowrap splitbelow splitright ignorecase smartcase
set expandtab shiftwidth=4 softtabstop=4 tabstop=4
set completeopt=menuone,noselect,popup pumheight=10
let &fillchars = 'eob: ,vert:│,stl: ,stlnc: '
set wildmenu wildmode=longest:full,full
set backspace=indent,eol,start
set ttimeoutlen=30
set belloff=all
set nomodeline
let s:state = $COAL_DATA .. '/vim'
for s:item in ['undo', 'swap']
  let s:path = s:state .. '/' .. s:item
  if !isdirectory(s:path)
    call mkdir(s:path, 'p', 0700)
  endif
endfor
let &undodir = s:state .. '/undo//'
let &directory = s:state .. '/swap//'
set swapfile
filetype plugin indent on
syntax enable

" Match the graphite that Coal paints behind the right pane.
highlight Normal        guifg=#ffffff guibg=#14161a cterm=NONE gui=NONE
highlight NonText       guifg=#596369 guibg=#14161a cterm=NONE gui=NONE
highlight EndOfBuffer   guifg=#14161a guibg=#14161a cterm=NONE gui=NONE
highlight StatusLine    guifg=#8abeb7 guibg=#14161a cterm=NONE gui=NONE
highlight StatusLineNC  guifg=#929da7 guibg=#14161a cterm=NONE gui=NONE
highlight StatusLineTerm guifg=#8abeb7 guibg=#14161a cterm=NONE gui=NONE
highlight StatusLineTermNC guifg=#929da7 guibg=#14161a cterm=NONE gui=NONE
highlight VertSplit     guifg=#485153 guibg=#14161a cterm=NONE gui=NONE
highlight CursorLine    guibg=#202629 cterm=NONE gui=NONE
highlight LineNr        guifg=#666e78 guibg=#14161a
highlight CursorLineNr  guifg=#8abeb7 guibg=#202629 cterm=bold gui=bold
highlight SignColumn    guibg=#14161a
highlight SpecialKey    guifg=#485153 guibg=#14161a
highlight TabLineFill   guifg=#929da7 guibg=#24282e cterm=NONE gui=NONE
highlight TabLineSel    guifg=#8abeb7 guibg=#24282e cterm=bold gui=bold
highlight TabLine       guifg=#a1acbb guibg=#24282e cterm=NONE gui=NONE
highlight CoalModified  guifg=#f0c674 guibg=#24282e cterm=NONE gui=NONE
highlight User1         guifg=#c5c8c6 guibg=#14161a cterm=NONE gui=NONE
highlight User2         guifg=#f0c674 guibg=#14161a cterm=NONE gui=NONE
highlight Visual        guibg=#344446 cterm=NONE gui=NONE
highlight Comment       guifg=#929da7 cterm=NONE gui=NONE
highlight String        guifg=#b5bd68 cterm=NONE gui=NONE
highlight Number        guifg=#de935f cterm=NONE gui=NONE
highlight Function      guifg=#81a2be cterm=NONE gui=NONE
highlight Statement     guifg=#b294bb cterm=NONE gui=NONE
highlight PreProc       guifg=#b294bb cterm=NONE gui=NONE
highlight Type          guifg=#8abeb7 cterm=NONE gui=NONE
highlight Constant      guifg=#de935f cterm=NONE gui=NONE
highlight Directory     guifg=#81a2be cterm=bold gui=bold
highlight Identifier    guifg=#8abeb7 cterm=NONE gui=NONE
highlight Special       guifg=#f0c674 cterm=NONE gui=NONE
highlight Pmenu         guifg=#c5c8c6 guibg=#202629 cterm=NONE gui=NONE
highlight PmenuSel      guifg=#ffffff guibg=#354748 cterm=NONE gui=NONE
highlight Terminal      guifg=#ffffff guibg=#14161a cterm=NONE gui=NONE
set cursorline
let g:coal_modes = {'n':'normal','i':'insert','v':'visual','V':'visual','R':'replace','t':'terminal'}
if get(g:, 'coal_journal', 0) | finish | endif
" Only render cached data on redraw. Keep paths out of the format string.
function! s:Context() abort
  let b:coal_branch = ''
  let b:coal_runtime = empty(&filetype) ? &syntax : &filetype
  if &buftype !=# '' | return | endif
  let dir = empty(expand('%')) ? getcwd() : expand('%:p:h')
  if &filetype ==# 'python'
    let b:coal_runtime = s:Python(dir) ==# 'python3' ? 'python3' : 'python · .venv'
  endif
  let head = findfile('.git/HEAD', escape(dir, ' ,') .. ';')
  if getftype(head) ==# 'file' && filereadable(head) && getfsize(head) < 4096
    let ref = get(readfile(head, '', 1), 0, '')
    let b:coal_branch = ref =~# '^ref: refs/heads/' ? strpart(ref,16) : strpart(ref,0,8)
  endif
endfunction
function! CoalVimPath() abort
  if &buftype ==# 'terminal' | return &filetype ==# 'fzf' ? 'Files' : 'Terminal' | endif
  if &filetype ==# 'netrw' | return 'Files' | endif
  let name = empty(expand('%')) ? '[No Name]' : expand('%:~:.')
  if &buftype !=# '' || name =~# '^[/~]' | return name | endif
  return fnamemodify(getcwd(), ':t') .. '/' .. name
endfunction
function! CoalVimFolder() abort
  let path = CoalVimPath()
  return path =~# '/' ? fnamemodify(path, ':h') .. ' /' : ''
endfunction
let &tabline = "%#TabLine#    %<%{CoalVimFolder()} %#TabLineSel#%{fnamemodify(CoalVimPath(),':t')}%#CoalModified#%{&bt ==# '' && &modified ? '  ●' : ''}%#TabLineFill#%=%{get(b:,'coal_branch','')}  "
let &statusline = "  %{get(g:coal_modes,mode(),mode())}   %1*%{get(b:,'coal_runtime',&ft)}%=%2*%{get(b:,'coal_issues','')}%*   %{line('.')}:%{col('.')}  %p%%  "
let g:netrw_banner = 0
let g:netrw_liststyle = 3
let g:netrw_winsize = 26
let g:netrw_keepdir = 1
let g:netrw_bufsettings = 'noma nomod nonu nobl nowrap ro nospell'
nnoremap <silent> <leader>e <Cmd>Lexplore<CR>
nnoremap <silent> <leader>b <Cmd>ls<CR>:buffer<Space>
nnoremap <silent> [b <Cmd>bprevious<CR>
nnoremap <silent> ]b <Cmd>bnext<CR>
nnoremap <silent> <Esc> :nohlsearch<CR>
nnoremap <silent> <leader>w <Cmd>write<CR>

function! s:Python(dir) abort
  let venv = finddir('.venv', escape(a:dir, ' ,') .. ';')
  let bin = venv .. '/bin/python'
  return !empty(venv) && executable(bin) ? fnamemodify(bin, ':p') : 'python3'
endfunction

" Color unsaved Python scratch work without changing native filetype detection.
function! s:ScratchSyntax() abort
  if &buftype ==# '' && empty(bufname()) && empty(&filetype) && empty(&syntax)
    setlocal syntax=python
    let b:coal_scratch_syntax = 1
  elseif exists('b:coal_scratch_syntax') && !empty(bufname())
    unlet b:coal_scratch_syntax
    if empty(&filetype) && &syntax ==# 'python' | setlocal syntax= | endif
  endif
endfunction
augroup CoalContext
  autocmd!
  autocmd BufEnter,BufFilePost * call <SID>ScratchSyntax()
  autocmd BufEnter,BufFilePost,FileType,DirChanged,FocusGained * call <SID>Context()
augroup END
if v:vim_did_enter
  call s:ScratchSyntax()
  call s:Context()
endif

function! s:OutputFloor() abort
  " A one-row terminal drops a printed line as soon as its newline arrives.
  return min([6, max([3, &lines / 8])])
endfunction
function! s:OutputRows() abort
  return max([s:OutputFloor(), get(t:, 'coal_output_rows', 0)])
endfunction
function! s:OpenOutput(buf, rows) abort
  " A count on :sbuffer selects a buffer, not the height of the new split.
  execute 'belowright keepalt sbuffer ' .. a:buf
  execute 'resize ' .. a:rows
endfunction
function! s:StyleOutput() abort
  setlocal nonumber nocursorline winfixheight nolist
  let name = substitute(fnamemodify(t:coal_run_file, ':t'), '%', '%%', 'g')
  let &l:statusline = '  python   ' .. name .. '  %= %{term_getstatus(bufnr())}  '
  " Keep plain spaces available to Python when it is waiting for input.
  tnoremap <silent> <buffer> <C-W><Space> <C-W>:call <SID>ToggleOutput()<CR>
endfunction
function! s:ToggleOutput() abort
  let buf = get(t:, 'coal_run', -1)
  if buf <= 0 || !bufloaded(buf) || getbufvar(buf, '&buftype') !=# 'terminal'
    echo 'No output yet · Space r to run Python'
    return
  endif
  let output = bufwinid(buf)
  if output > 0
    if winnr('$') > 1
      if winheight(output) >= s:OutputFloor()
        let t:coal_output_rows = winheight(output)
      endif
      call win_execute(output, 'hide')
    endif
    return
  endif
  let origin = win_getid()
  try
    call s:OpenOutput(buf, s:OutputRows())
    call s:StyleOutput()
  finally
    call win_gotoid(origin)
  endtry
endfunction
function! s:RunFile() abort
  let file = expand('%:p')
  if empty(file) || &buftype !=# '' || expand('%:e') !=# 'py'
    echo 'Save a Python file first with :w name.py'
    return
  endif
  let previous = get(t:, 'coal_run', -1)
  if previous > 0 && term_getstatus(previous) =~# 'running'
    echo 'Python is still running'
    return
  endif
  update
  if !filereadable(file) || &modified
    echoerr 'Save the file before running it'
    return
  endif
  let origin = win_getid()
  let cmd = [s:Python(expand('%:p:h')), '-u', file]
  let output = previous > 0 && getbufvar(previous, '&buftype') ==# 'terminal' ? bufwinid(previous) : -1
  let opts = {'norestore': 1}
  try
    " Keep the split and its user-selected height across runs. A hidden
    " result or a window since repurposed for editing gets a fresh split.
    if output > 0 && win_gotoid(output) && bufnr() == previous
      " Size the terminal before Python starts, including very short jobs.
      if winheight(0) < s:OutputFloor()
        execute 'resize ' .. s:OutputRows()
      endif
      let opts.curwin = 1
    else
      call win_gotoid(origin)
      let opts.term_rows = s:OutputRows()
    endif
    let started = term_start(cmd, opts)
    if started <= 0
      echoerr 'Python could not start'
      return
    endif
    let t:coal_run = started
    let t:coal_run_file = file
    call s:StyleOutput()
    if previous > 0 && previous != started && getbufvar(previous, '&buftype') ==# 'terminal' && empty(win_findbuf(previous))
      execute 'bwipeout ' .. previous
    endif
  finally
    call win_gotoid(origin)
  endtry
endfunction
nnoremap <silent> <leader>r <Cmd>call <SID>RunFile()<CR>
nnoremap <silent> <leader>t <Cmd>call <SID>ToggleOutput()<CR>
