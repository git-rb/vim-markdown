" SPDX-FileCopyrightText: © 2022 Caleb Maclennan <caleb@alerque.com>
" SPDX-FileCopyrightText: © 2009 Benjamin D. Williams <benw@plasticboy.com>
" SPDX-License-Identifier: MIT

scriptencoding utf-8

if exists('b:did_indent') | finish | endif
let b:did_indent = 1

setlocal indentexpr=GetMarkdownIndent()
setlocal nolisp
setlocal autoindent

" Automatically continue blockquote on line break
setlocal formatoptions+=r
setlocal comments=b:>
if get(g:, 'vim_markdown_auto_insert_bullets', 1)
    " Do not automatically insert bullets when auto-wrapping with text-width
    setlocal formatoptions-=c
    " Accept various markers as bullets
    setlocal comments+=b:*,b:+,b:-
endif

" Only define the function once
if exists('*GetMarkdownIndent') | finish | endif

function! s:BuildMarkdownFenceCache() abort
    if exists('b:mkd_indent_fence_cache_tick') && b:mkd_indent_fence_cache_tick == b:changedtick
        return
    endif

    let l:ranges = []
    let l:max = line('$')
    let l:fence = ''
    let l:start = 0
    let l:in_front_matter = 0
    let l:fm_start = 0
    let l:want_frontmatter = get(g:, 'vim_markdown_frontmatter', 0)

    for l:i in range(1, l:max)
        let l:line = getline(l:i)

        " YAML front matter only at start of file
        if l:want_frontmatter
            if !l:in_front_matter && l:fence ==# '' && l:i == 1 && l:line ==# '---'
                let l:in_front_matter = 1
                let l:fm_start = l:i
                continue
            elseif l:in_front_matter
                if l:line ==# '---' && l:i > 1
                    call add(l:ranges, [l:fm_start, l:i])
                    let l:in_front_matter = 0
                    let l:fm_start = 0
                endif
                continue
            endif
        endif

        " Fenced code blocks
        if l:fence ==# ''
            if l:line =~# '^\s*\%(>\s*\)\?\(`\{3,}\|[~]\{3,}\)'
                let l:fence = matchstr(l:line, '\(`\{3,}\|[~]\{3,}\)')
                let l:start = l:i
            endif
        else
            let l:close_pat = '^\s*\%(>\s*\)\?' . escape(l:fence, '\') . '\s*$'
            if l:line =~# l:close_pat
                call add(l:ranges, [l:start, l:i])
                let l:fence = ''
                let l:start = 0
            endif
        endif
    endfor

    if l:in_front_matter
        call add(l:ranges, [l:fm_start, l:max])
    endif
    if l:fence !=# ''
        call add(l:ranges, [l:start, l:max])
    endif

    let b:mkd_indent_fence_ranges = l:ranges
    let b:mkd_indent_fence_cache_tick = b:changedtick
endfunction

function! s:IsMkdCode(lnum) abort
    if a:lnum < 1 || a:lnum > line('$')
        return 0
    endif

    call s:BuildMarkdownFenceCache()

    for [l:start, l:end] in b:mkd_indent_fence_ranges
        if a:lnum < l:start
            return 0
        endif
        if a:lnum <= l:end
            return 1
        endif
    endfor

    return 0
endfunction

function! s:IsLiStart(line) abort
    return a:line !~# '^ *\([*-]\)\%( *\1\)\{2}\%( \|\1\)*$' &&
      \    a:line =~# '^\s*[*+-] \+'
endfunction

function! s:IsHeaderLine(line) abort
    return a:line =~# '^\s*#\+\s\+'
endfunction

function! s:IsBlankLine(line) abort
    return a:line =~# '^$'
endfunction

function! s:PrevNonBlank(lnum) abort
    let l:i = a:lnum
    while l:i > 0 && s:IsBlankLine(getline(l:i))
        let l:i -= 1
    endwhile
    return l:i
endfunction

function! GetMarkdownIndent() abort
    if v:lnum > 2 && s:IsBlankLine(getline(v:lnum - 1)) && s:IsBlankLine(getline(v:lnum - 2))
        return 0
    endif

    let l:list_ind = get(g:, 'vim_markdown_new_list_item_indent', 4)

    " Find a non-blank line above the current line.
    let l:lnum = s:PrevNonBlank(v:lnum - 1)

    " At the start of the file use zero indent.
    if l:lnum == 0
        return 0
    endif

    let l:ind = indent(l:lnum)
    let l:line = getline(l:lnum)    " Last non-blank line
    let l:cline = getline(v:lnum)   " Current line

    if s:IsLiStart(l:cline)
        " Current line is the first line of a list item, do not change indent
        return indent(v:lnum)
    elseif s:IsHeaderLine(l:cline) && !s:IsMkdCode(v:lnum)
        " Current line is a real Markdown header, do not indent
        return 0
    elseif s:IsLiStart(l:line)
        if s:IsMkdCode(l:lnum)
            return l:ind
        else
            " Last line is the first line of a list item, increase indent
            return l:ind + l:list_ind
        endif
    else
        return l:ind
    endif
endfunction
