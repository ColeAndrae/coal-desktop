" A plain daily Markdown document. Share Code's typography and colors only.
let g:coal_journal = 1
execute 'source ' .. fnameescape(expand('<sfile>:p:h') .. '/coal.vim')
set nomodeline viminfo= noshowmode laststatus=2
set nonumber norelativenumber signcolumn=no nolist nocursorline
set wrap linebreak breakindent textwidth=0 conceallevel=0
set tabstop=2 shiftwidth=2 softtabstop=2
let s:dir = $COAL_DATA .. '/journal'
if !isdirectory(s:dir) | call mkdir(s:dir,'p',0700) | endif
execute 'cd ' .. fnameescape(s:dir)
let &tabline = "%#TabLine#    journal  /  %#TabLineSel#%{expand('%:t:r')}%#CoalModified#%{&modified ? '  ●' : ''}%#TabLineFill#%="
let &statusline = "  %{get(g:coal_modes,mode(),mode())}   %1*markdown%=%2*%{get(b:,'coal_notice','')}%*   %{line('.')}:%{col('.')}  "
nnoremap <silent> <leader>w <Cmd>write<CR>
" Screen lines while composing prose. Counts still address physical lines.
nnoremap <expr> j v:count ? 'j' : 'gj'
nnoremap <expr> k v:count ? 'k' : 'gk'

function! s:Markdown() abort
  setlocal nonumber norelativenumber signcolumn=no nolist nocursorline
  setlocal wrap linebreak breakindent textwidth=0 conceallevel=0
  setlocal formatoptions-=c formatoptions-=r formatoptions-=o
  if exists('b:coal_math') | return | endif
  let b:coal_math=1
  " Keep the markup editable. Use Vim's shipped TeX syntax inside math.
  unlet! b:current_syntax
  syntax include @CoalTeX syntax/tex.vim
  let b:current_syntax='markdown'
  syntax region CoalDisplay matchgroup=Special start=/\$\$/ end=/\$\$/ keepend contains=@CoalTeX
  syntax region CoalInline matchgroup=Special start=/\\\@<!\$\$\@!\ze\S/ skip=/\\\$/ end=/\S\zs\$/ oneline keepend contains=@CoalTeX
  syntax region CoalEquation matchgroup=Special start=/\\\[/ end=/\\\]/ keepend contains=@CoalTeX
  syntax region CoalMath matchgroup=Special start=/\\(/ end=/\\)/ oneline keepend contains=@CoalTeX
  highlight Title guifg=#92c9c1 gui=bold
  highlight! link CoalDisplay Identifier
  highlight! link CoalInline Identifier
  highlight! link CoalEquation Identifier
  highlight! link CoalMath Identifier
endfunction
function! s:Open(date) abort
  let today = strftime('%Y-%m-%d')
  let date = empty(a:date) ? today : a:date
  if date !~# '^\d\{4}-\d\d-\d\d$' || strftime('%Y-%m-%d',strptime('%Y-%m-%d',date)) !=# date
    echoerr 'Use YYYY-MM-DD'
    return
  endif
  let target = s:dir .. '/' .. date .. '.md'
  if expand('%:p') ==# target && exists('b:coal_day') | return | endif
  if &modified
    let b:coal_notice = 'save before switching days'
    return
  endif
  if index(['','file'],getftype(target)) < 0
    echoerr 'Expected a regular journal file'
    return
  endif
  execute 'keepalt edit ' .. fnameescape(target)
  let b:coal_day = date
  let b:coal_today = date ==# today
  let b:coal_notice = ''
  normal! G$
endfunction
function! s:Rollover() abort
  if !empty(popup_list()) | return | endif
  if get(b:,'coal_today',0) && b:coal_day !=# strftime('%Y-%m-%d')
    if &modified
      let b:coal_notice = 'draft for ' .. b:coal_day .. ' · :w to save and open today'
      return
    endif
    call s:Open('')
  endif
endfunction
function! s:Saved() abort
  let b:coal_notice=''
  " Finish Vim's write first. Never change buffers mid-write or discard edits.
  if get(b:,'coal_today',0) && b:coal_day !=# strftime('%Y-%m-%d')
    call timer_start(1,{-> s:Rollover()})
  endif
endfunction
function! s:Midnight(timer) abort
  " A session can stay open and focused overnight. Recheck after sleep,
  " clock changes and daylight saving without polling while writing.
  let now = localtime()
  let elapsed = str2nr(strftime('%H',now))*3600 + str2nr(strftime('%M',now))*60 + str2nr(strftime('%S',now))
  let g:coal_journal_timer = timer_start(max([1,min([3600,86400-elapsed])])*1000,function('s:Midnight'))
  if a:timer >= 0 && mode() !~# '^[RrvV]' | call s:Rollover() | endif
endfunction
command! -nargs=? Journal call <SID>Open(<q-args>)
augroup CoalDaily
  autocmd!
  autocmd FileType markdown call <SID>Markdown()
  " Nested events let the new date run filetype, syntax and TeX setup.
  autocmd FocusGained,VimResume,CursorHold * ++nested call <SID>Rollover()
  autocmd BufWritePost *.md call <SID>Saved()
  autocmd VimEnter * ++nested call <SID>Open('')
augroup END
if exists('g:coal_journal_timer') | call timer_stop(g:coal_journal_timer) | endif
call s:Midnight(-1)

" Toggle a quiet reading view in the current buffer, including unsaved text.
" Conceal markup with Vim's shipped Markdown syntax. Math stays in source form.
function! s:ReadView() abort
  if &filetype !=# 'markdown' | return | endif
  let w:coal_reading = !get(w:, 'coal_reading', 0)
  if w:coal_reading
    setlocal conceallevel=2 concealcursor=n
    syntax match CoalHeading /^#\+\s\+/ conceal
    syntax match CoalBullet /^\s*[-*+]\ze\s/ conceal cchar=•
  else
    setlocal conceallevel=0 concealcursor=
  endif
endfunction
nnoremap <silent> <leader>p <Cmd>call <SID>ReadView()<CR>
