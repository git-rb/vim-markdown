" SPDX-FileCopyrightText: © 2022 Caleb Maclennan <caleb@alerque.com>
" SPDX-FileCopyrightText: © 2009 Benjamin D. Williams <benw@plasticboy.com>
" SPDX-License-Identifier: MIT

scriptencoding utf-8

" TODO print messages when on visual mode. I only see VISUAL, not the messages.

" Function interface philosophy:
"
" - functions take arbitrary line numbers as parameters.
"   Current cursor line is only a suitable default parameter.
"
" - only functions that bind directly to user actions:
"
"   - print error messages.
"     All intermediate functions limit themselves return `0` to indicate an error.
"
"   - move the cursor. All other functions do not move the cursor.

" For each level, contains the regexp that matches at that level only.
" Require at least one space after ATX #'s so #include is not a header.
let s:levelRegexpDict = {
    \ 1: '\v^(#\s+.+|.+\n=+$)',
    \ 2: '\v^(##\s+.+|.+\n-+$)',
    \ 3: '\v^###\s+.+',
    \ 4: '\v^####\s+.+',
    \ 5: '\v^#####\s+.+',
    \ 6: '\v^######\s+.+'
\ }

" Matches any header level of any type.
let s:headersRegexp = '\v^(#\s+.+|.+\n(=+|-+)$)'

function! s:GetHeaderLineNum(...) abort
    if a:0 == 0
        let l:l = line('.')
    else
        let l:l = a:1
    endif
    while l:l > 0
        if join(getline(l:l, l:l + 1), "\n") =~# s:headersRegexp
            return l:l
        endif
        let l:l -= 1
    endwhile
    return 0
endfunction

function! s:MoveToCurHeader() abort
    let l:lineNum = s:GetHeaderLineNum()
    if l:lineNum !=# 0
        call cursor(l:lineNum, 1)
    else
        echo 'outside any header'
    endif
    return l:lineNum
endfunction

function! s:MoveToNextHeader() abort
    if search(s:headersRegexp, 'W') == 0
        echo 'no next header'
    endif
endfunction

function! s:MoveToPreviousHeader() abort
    let l:curHeaderLineNumber = s:GetHeaderLineNum()
    let l:noPreviousHeader = 0
    if l:curHeaderLineNumber <= 1
        let l:noPreviousHeader = 1
    else
        let l:previousHeaderLineNumber = s:GetHeaderLineNum(l:curHeaderLineNumber - 1)
        if l:previousHeaderLineNumber == 0
            let l:noPreviousHeader = 1
        else
            call cursor(l:previousHeaderLineNumber, 1)
        endif
    endif
    if l:noPreviousHeader
        echo 'no previous header'
    endif
endfunction

function! s:GetHeaderLevel(...) abort
    if a:0 == 0
        let l:line = line('.')
    else
        let l:line = a:1
    endif
    let l:linenum = s:GetHeaderLineNum(l:line)
    if l:linenum !=# 0
        return s:GetLevelOfHeaderAtLine(l:linenum)
    endif
    return 0
endfunction

function! s:GetHeaderList() abort
    let l:bufnr = bufnr('%')
    let l:fenced_block = 0
    let l:front_matter = 0
    let l:header_list = []
    let l:vim_markdown_frontmatter = get(g:, 'vim_markdown_frontmatter', 0)
    let l:fence_str = ''

    for l:i in range(1, line('$'))
        let l:lineraw = getline(l:i)

        " Exclude lines in fenced code blocks.
        if l:fenced_block == 0
            if l:lineraw =~# '^\s*\%(>\s*\)\?\(`\{3,}\|[~]\{3,}\)'
                let l:fenced_block = 1
                let l:fence_str = matchstr(l:lineraw, '\(`\{3,}\|[~]\{3,}\)')
            elseif l:vim_markdown_frontmatter == 1
                if l:front_matter == 1
                    if l:lineraw ==# '---'
                        let l:front_matter = 0
                    endif
                elseif l:i == 1
                    if l:lineraw ==# '---'
                        let l:front_matter = 1
                    endif
                endif
            endif
        else
            let l:close_pat = '^\s*\%(>\s*\)\?' . escape(l:fence_str, '\') . '\s*$'
            if l:lineraw =~# l:close_pat
                let l:fenced_block = 0
                let l:fence_str = ''
            endif
        endif

        if join(getline(l:i, l:i + 1), "\n") =~# s:headersRegexp && l:lineraw =~# '^\S'
            let l:is_header = 1
        else
            let l:is_header = 0
        endif

        if l:is_header && !l:fenced_block && !l:front_matter
            let l:text = l:lineraw
            if l:text =~# '^#\+\s\+'
                let l:text = substitute(l:text, '^#\+\s\+', '', '')
                let l:text = substitute(l:text, '\s\+#*\s*$', '', '')
            endif
            let l:level = s:GetHeaderLevel(l:i)
            let l:item = {'level': l:level, 'text': l:text, 'lnum': l:i, 'bufnr': l:bufnr}
            call add(l:header_list, l:item)
        endif
    endfor

    return l:header_list
endfunction

function! s:GetLevelOfHeaderAtLine(linenum) abort
    let l:lines = join(getline(a:linenum, a:linenum + 1), "\n")
    for l:key in keys(s:levelRegexpDict)
        if l:lines =~# get(s:levelRegexpDict, l:key)
            return l:key
        endif
    endfor
    return 0
endfunction

function! s:MoveToParentHeader() abort
    let l:linenum = s:GetParentHeaderLineNumber()
    if l:linenum != 0
        call setpos("''", getpos('.'))
        call cursor(l:linenum, 1)
    else
        echo 'no parent header'
    endif
endfunction

function! s:GetParentHeaderLineNumber(...) abort
    if a:0 == 0
        let l:line = line('.')
    else
        let l:line = a:1
    endif
    let l:level = s:GetHeaderLevel(l:line)
    if l:level > 1
        return s:GetPreviousHeaderLineNumberAtLevel(l:level - 1, l:line)
    endif
    return 0
endfunction

function! s:GetNextHeaderLineNumberAtLevel(level, ...) abort
    if a:0 < 1
        let l:line = line('.')
    else
        let l:line = a:1
    endif
    let l:l = l:line
    while l:l <= line('$')
        if join(getline(l:l, l:l + 1), "\n") =~# get(s:levelRegexpDict, a:level)
            return l:l
        endif
        let l:l += 1
    endwhile
    return 0
endfunction

function! s:GetPreviousHeaderLineNumberAtLevel(level, ...) abort
    if a:0 == 0
        let l:line = line('.')
    else
        let l:line = a:1
    endif
    let l:l = l:line
    while l:l > 0
        if join(getline(l:l, l:l + 1), "\n") =~# get(s:levelRegexpDict, a:level)
            return l:l
        endif
        let l:l -= 1
    endwhile
    return 0
endfunction

function! s:MoveToNextSiblingHeader() abort
    let l:curHeaderLineNumber = s:GetHeaderLineNum()
    let l:curHeaderLevel = s:GetLevelOfHeaderAtLine(l:curHeaderLineNumber)
    let l:curHeaderParentLineNumber = s:GetParentHeaderLineNumber()
    let l:nextHeaderSameLevelLineNumber = s:GetNextHeaderLineNumberAtLevel(l:curHeaderLevel, l:curHeaderLineNumber + 1)
    let l:noNextSibling = 0
    if l:nextHeaderSameLevelLineNumber == 0
        let l:noNextSibling = 1
    else
        let l:nextHeaderSameLevelParentLineNumber = s:GetParentHeaderLineNumber(l:nextHeaderSameLevelLineNumber)
        if l:curHeaderParentLineNumber == l:nextHeaderSameLevelParentLineNumber
            call cursor(l:nextHeaderSameLevelLineNumber, 1)
        else
            let l:noNextSibling = 1
        endif
    endif
    if l:noNextSibling
        echo 'no next sibling header'
    endif
endfunction

function! s:MoveToPreviousSiblingHeader() abort
    let l:curHeaderLineNumber = s:GetHeaderLineNum()
    let l:curHeaderLevel = s:GetLevelOfHeaderAtLine(l:curHeaderLineNumber)
    let l:curHeaderParentLineNumber = s:GetParentHeaderLineNumber()
    let l:previousHeaderSameLevelLineNumber = s:GetPreviousHeaderLineNumberAtLevel(l:curHeaderLevel, l:curHeaderLineNumber - 1)
    let l:noPreviousSibling = 0
    if l:previousHeaderSameLevelLineNumber == 0
        let l:noPreviousSibling = 1
    else
        let l:previousHeaderSameLevelParentLineNumber = s:GetParentHeaderLineNumber(l:previousHeaderSameLevelLineNumber)
        if l:curHeaderParentLineNumber == l:previousHeaderSameLevelParentLineNumber
            call cursor(l:previousHeaderSameLevelLineNumber, 1)
        else
            let l:noPreviousSibling = 1
        endif
    endif
    if l:noPreviousSibling
        echo 'no previous sibling header'
    endif
endfunction

function! s:Toc(...) abort
    if a:0 > 0
        let l:window_type = a:1
    else
        let l:window_type = 'vertical'
    endif

    let l:cursor_line = line('.')
    let l:cursor_header = 0
    let l:header_list = s:GetHeaderList()
    let l:indented_header_list = []
    if len(l:header_list) == 0
        echomsg 'Toc: No headers.'
        return
    endif
    let l:header_max_len = 0
    let l:vim_markdown_toc_autofit = get(g:, 'vim_markdown_toc_autofit', 0)

    for l:h in l:header_list
        if l:cursor_header == 0
            let l:header_line = l:h.lnum
            if l:header_line == l:cursor_line
                let l:cursor_header = index(l:header_list, l:h) + 1
            elseif l:header_line > l:cursor_line
                let l:cursor_header = index(l:header_list, l:h)
            endif
        endif

        let l:text = repeat('  ', l:h.level - 1) . l:h.text
        let l:total_len = strdisplaywidth(l:text)
        if l:total_len > l:header_max_len
            let l:header_max_len = l:total_len
        endif

        let l:item = {'lnum': l:h.lnum, 'text': l:text, 'valid': 1, 'bufnr': l:h.bufnr, 'col': 1}
        call add(l:indented_header_list, l:item)
    endfor

    call setloclist(0, l:indented_header_list)

    if l:window_type ==# 'horizontal'
        lopen
    elseif l:window_type ==# 'vertical'
        vertical lopen
        if (&columns / 2) > l:header_max_len && l:vim_markdown_toc_autofit == 1
            execute 'vertical resize ' . (l:header_max_len + 1 + 3)
        else
            execute 'vertical resize ' . (&columns / 2)
        endif
    elseif l:window_type ==# 'tab'
        tab lopen
    else
        lopen
    endif

    setlocal modifiable
    for l:i in range(1, line('$'))
        let l:d = getloclist(0)[l:i - 1]
        call setline(l:i, l:d.text)
    endfor
    setlocal nomodified
    setlocal nomodifiable
    execute 'normal! ' . l:cursor_header . 'G'
endfunction

function! s:InsertToc(format, ...) abort
    if a:0 > 0
        if type(a:1) != type(0)
            echohl WarningMsg
            echomsg '[vim-markdown] Invalid argument, must be an integer >= 2.'
            echohl None
            return
        endif
        let l:max_level = a:1
        if l:max_level < 2
            echohl WarningMsg
            echomsg '[vim-markdown] Maximum level cannot be smaller than 2.'
            echohl None
            return
        endif
    else
        let l:max_level = 0
    endif

    let l:toc = []
    let l:header_list = s:GetHeaderList()
    if len(l:header_list) == 0
        echomsg 'InsertToc: No headers.'
        return
    endif

    if a:format ==# 'numbers'
        let l:h2_count = 0
        for l:header in l:header_list
            if l:header.level == 2
                let l:h2_count += 1
            endif
        endfor
        let l:max_h2_number_len = strlen(string(l:h2_count))
    else
        let l:max_h2_number_len = 0
    endif

    let l:h2_count = 0
    for l:header in l:header_list
        let l:level = l:header.level
        if l:level == 1
            continue
        elseif l:max_level != 0 && l:level > l:max_level
            continue
        elseif l:level == 2
            if a:format ==# 'bullets'
                let l:indent = ''
                let l:marker = '* '
            else
                let l:h2_count += 1
                let l:number_len = strlen(string(l:h2_count))
                let l:indent = repeat(' ', l:max_h2_number_len - l:number_len)
                let l:marker = l:h2_count . '. '
            endif
        else
            let l:indent = repeat(' ', l:max_h2_number_len + 2 * (l:level - 2))
            let l:marker = '* '
        endif
        let l:text = '[' . l:header.text . ']'
        let l:link = '(#' . substitute(tolower(l:header.text), '\v[ ]+', '-', 'g') . ')'
        let l:line = l:indent . l:marker . l:text . l:link
        call add(l:toc, l:line)
    endfor

    call append(line('.'), l:toc)
endfunction

function! s:SetexToAtx(line1, line2) abort
    let l:originalNumLines = line('$')
    execute 'silent! ' . a:line1 . ',' . a:line2 . 'substitute/\v(.*\S.*)\n\=+$/# \1/'

    let l:changed = l:originalNumLines - line('$')
    execute 'silent! ' . a:line1 . ',' . (a:line2 - l:changed) . 'substitute/\v(.*\S.*)\n-+$/## \1'
    return l:originalNumLines - line('$')
endfunction

function! s:HeaderDecrease(line1, line2, ...) abort
    if a:0 > 0
        let l:increase = a:1
    else
        let l:increase = 0
    endif

    if l:increase
        let l:forbiddenLevel = 6
        let l:replaceLevels = [5, 1]
        let l:levelDelta = 1
    else
        let l:forbiddenLevel = 1
        let l:replaceLevels = [2, 6]
        let l:levelDelta = -1
    endif

    for l:line in range(a:line1, a:line2)
        if join(getline(l:line, l:line + 1), "\n") =~# s:levelRegexpDict[l:forbiddenLevel]
            echomsg 'There is an h' . l:forbiddenLevel . ' at line ' . l:line . '. Aborting.'
            return
        endif
    endfor

    let l:numSubstitutions = s:SetexToAtx(a:line1, a:line2)
    let l:flags = (&gdefault ? '' : 'g')

    for l:level in range(l:replaceLevels[0], l:replaceLevels[1], -l:levelDelta)
        execute 'silent! ' . a:line1 . ',' . (a:line2 - l:numSubstitutions) . 'substitute/' . s:levelRegexpDict[l:level] . '/' . repeat('#', l:level + l:levelDelta) . '/' . l:flags
    endfor
endfunction

function! s:TableFormat() abort
    let l:pos = getpos('.')

    if get(g:, 'vim_markdown_borderless_table', 0)
        normal! {
        call search('|')
        execute 'silent .,''}s/\v^(\s{0,})\|?([^\|])/\1|\2/e'

        normal! {
        call search('|')
        execute 'silent .,''}s/\v([^\|])\|?(\s{0,})$/\1|\2/e'
    endif

    normal! {
    call search('|')
    normal! j
    let l:flags = (&gdefault ? '' : 'g')
    execute 's/\(:\@<!-:\@!\|[^|:-]\)//e' . l:flags
    execute 's/--/-/e' . l:flags
    Tabularize /\(\\\)\@<!|
    execute 's/:\( \+\)|/\1:|/e' . l:flags
    execute 's/|\( \+\):/|:\1/e' . l:flags
    execute 's/|:\?\zs[ -]\+\ze:\?|/\=repeat("-", len(submatch(0)))/' . l:flags
    call setpos('.', l:pos)
endfunction

function! s:VisMove(f) abort
    normal! gv
    call function(a:f)()
endfunction

function! s:MapNormVis(rhs, lhs) abort
    execute 'nnoremap <buffer><silent> ' . a:rhs . ' :call ' . a:lhs . '()<cr>'
    execute 'vnoremap <buffer><silent> ' . a:rhs . ' <esc>:call <sid>VisMove(''' . a:lhs . ''')<cr>'
endfunction

function! s:FindCornerOfSyntax(lnum, col, step) abort
    let l:col = a:col
    let l:syn = synIDattr(synID(a:lnum, l:col, 1), 'name')
    while synIDattr(synID(a:lnum, l:col, 1), 'name') ==# l:syn
        let l:col += a:step
    endwhile
    return l:col - a:step
endfunction

function! s:FindNextSyntax(lnum, col, name) abort
    let l:col = a:col
    let l:step = 1
    while synIDattr(synID(a:lnum, l:col, 1), 'name') !=# a:name
        let l:col += l:step
    endwhile
    return [a:lnum, l:col]
endfunction

function! s:FindCornersOfSyntax(lnum, col) abort
    return [<sid>FindLeftOfSyntax(a:lnum, a:col), <sid>FindRightOfSyntax(a:lnum, a:col)]
endfunction

function! s:FindRightOfSyntax(lnum, col) abort
    return <sid>FindCornerOfSyntax(a:lnum, a:col, 1)
endfunction

function! s:FindLeftOfSyntax(lnum, col) abort
    return <sid>FindCornerOfSyntax(a:lnum, a:col, -1)
endfunction

function! s:Markdown_GetUrlForPosition(lnum, col) abort
    let l:lnum = a:lnum
    let l:col = a:col
    let l:syn = synIDattr(synID(l:lnum, l:col, 1), 'name')

    if l:syn ==# 'mkdInlineURL' || l:syn ==# 'mkdURL' || l:syn ==# 'mkdLinkDefTarget'
        " Do nothing.
    elseif l:syn ==# 'mkdLink'
        let [l:lnum, l:col] = <sid>FindNextSyntax(l:lnum, l:col, 'mkdURL')
        let l:syn = 'mkdURL'
    elseif l:syn ==# 'mkdDelimiter'
        let l:line = getline(l:lnum)
        let l:char = l:line[l:col - 1]
        if l:char ==# '<'
            let l:col += 1
        elseif l:char ==# '>' || l:char ==# ')'
            let l:col -= 1
        elseif l:char ==# '[' || l:char ==# ']' || l:char ==# '('
            let [l:lnum, l:col] = <sid>FindNextSyntax(l:lnum, l:col, 'mkdURL')
        else
            return ''
        endif
    else
        return ''
    endif

    let [l:left, l:right] = <sid>FindCornersOfSyntax(l:lnum, l:col)
    return getline(l:lnum)[l:left - 1 : l:right - 1]
endfunction

function! s:OpenUrlUnderCursor() abort
    let l:url = s:Markdown_GetUrlForPosition(line('.'), col('.'))
    if l:url !=# ''
        if l:url =~? 'http[s]\?:\/\/[[:alnum:]%\/_#.-]*'
            " Do nothing.
        else
            let l:url = expand(expand('%:h') . '/' . l:url)
        endif
        call s:VersionAwareNetrwBrowseX(l:url)
    else
        echomsg 'The cursor is not on a link.'
    endif
endfunction

if !exists('*s:EditUrlUnderCursor')
    function! s:EditUrlUnderCursor() abort
        let l:editmethod = ''
        if exists('g:vim_markdown_edit_url_in')
            if g:vim_markdown_edit_url_in ==# 'tab'
                let l:editmethod = 'tabnew'
            elseif g:vim_markdown_edit_url_in ==# 'vsplit'
                let l:editmethod = 'vsp'
            elseif g:vim_markdown_edit_url_in ==# 'hsplit'
                let l:editmethod = 'sp'
            else
                let l:editmethod = 'edit'
            endif
        else
            let l:editmethod = 'edit'
        endif

        let l:url = s:Markdown_GetUrlForPosition(line('.'), col('.'))
        if l:url !=# ''
            if get(g:, 'vim_markdown_autowrite', 0)
                write
            endif
            let l:anchor = ''
            if get(g:, 'vim_markdown_follow_anchor', 0)
                let l:parts = split(l:url, '#', 1)
                if len(l:parts) == 2
                    let [l:url, l:anchor] = l:parts
                    let l:anchorexpr = get(g:, 'vim_markdown_anchorexpr', '')
                    if l:anchorexpr !=# ''
                        let l:anchor = eval(substitute(
                            \ l:anchorexpr, 'v:anchor',
                            \ escape('"' . l:anchor . '"', '"'), ''))
                    endif
                endif
            endif
            if l:url !=# ''
                let l:ext = ''
                if get(g:, 'vim_markdown_no_extensions_in_markdown', 0)
                    if exists('g:vim_markdown_auto_extension_ext')
                        let l:ext = '.' . g:vim_markdown_auto_extension_ext
                    else
                        let l:ext = '.md'
                    endif
                endif
                let l:url = fnameescape(fnamemodify(expand('%:h') . '/' . l:url . l:ext, ':.'))
                execute l:editmethod l:url
            endif
            if l:anchor !=# ''
                call search(l:anchor, 's')
            endif
        else
            execute l:editmethod . ' <cfile>'
        endif
    endfunction
endif

function! s:VersionAwareNetrwBrowseX(url) abort
    if has('patch-9.1.1588')
        call netrw#BrowseX(a:url)
    elseif has('patch-7.4.567')
        call netrw#BrowseX(a:url, 0)
    else
        call netrw#NetrwBrowseX(a:url, 0)
    endif
endfunction

function! s:MapNotHasmapto(lhs, rhs) abort
    if !hasmapto('<Plug>' . a:rhs)
        execute 'nmap <buffer>' . a:lhs . ' <Plug>' . a:rhs
        execute 'vmap <buffer>' . a:lhs . ' <Plug>' . a:rhs
    endif
endfunction

call <sid>MapNormVis('<Plug>Markdown_MoveToNextHeader', '<sid>MoveToNextHeader')
call <sid>MapNormVis('<Plug>Markdown_MoveToPreviousHeader', '<sid>MoveToPreviousHeader')
call <sid>MapNormVis('<Plug>Markdown_MoveToNextSiblingHeader', '<sid>MoveToNextSiblingHeader')
call <sid>MapNormVis('<Plug>Markdown_MoveToPreviousSiblingHeader', '<sid>MoveToPreviousSiblingHeader')
call <sid>MapNormVis('<Plug>Markdown_MoveToParentHeader', '<sid>MoveToParentHeader')
call <sid>MapNormVis('<Plug>Markdown_MoveToCurHeader', '<sid>MoveToCurHeader')
nnoremap <Plug>Markdown_OpenUrlUnderCursor :call <sid>OpenUrlUnderCursor()<cr>
nnoremap <Plug>Markdown_EditUrlUnderCursor :call <sid>EditUrlUnderCursor()<cr>

if !get(g:, 'vim_markdown_no_default_key_mappings', 0)
    call <sid>MapNotHasmapto(']]', 'Markdown_MoveToNextHeader')
    call <sid>MapNotHasmapto('[[', 'Markdown_MoveToPreviousHeader')
    call <sid>MapNotHasmapto('][', 'Markdown_MoveToNextSiblingHeader')
    call <sid>MapNotHasmapto('[]', 'Markdown_MoveToPreviousSiblingHeader')
    call <sid>MapNotHasmapto(']u', 'Markdown_MoveToParentHeader')
    call <sid>MapNotHasmapto(']h', 'Markdown_MoveToCurHeader')
    call <sid>MapNotHasmapto('gx', 'Markdown_OpenUrlUnderCursor')
    call <sid>MapNotHasmapto('ge', 'Markdown_EditUrlUnderCursor')
endif

command! -buffer -range=% HeaderDecrease call s:HeaderDecrease(<line1>, <line2>)
command! -buffer -range=% HeaderIncrease call s:HeaderDecrease(<line1>, <line2>, 1)
command! -buffer -range=% SetexToAtx call s:SetexToAtx(<line1>, <line2>)
command! -buffer -range TableFormat call s:TableFormat()
command! -buffer Toc call s:Toc()
command! -buffer Toch call s:Toc('horizontal')
command! -buffer Tocv call s:Toc('vertical')
command! -buffer Toct call s:Toc('tab')
command! -buffer -nargs=? InsertToc call s:InsertToc('bullets', <args>)
command! -buffer -nargs=? InsertNToc call s:InsertToc('numbers', <args>)

if exists('g:vim_markdown_fenced_languages')
    let s:filetype_dict = {}
    for s:filetype in g:vim_markdown_fenced_languages
        let l:key = matchstr(s:filetype, '^[^=]*')
        let l:val = matchstr(s:filetype, '[^=]*$')
        let s:filetype_dict[l:key] = l:val
    endfor
else
    let s:filetype_dict = {
        \ 'c++': 'cpp',
        \ 'viml': 'vim',
        \ 'bash': 'sh',
        \ 'ini': 'dosini'
    \ }
endif

function! s:MarkdownHighlightSources(force) abort
    let l:filetypes = {}
    for l:line in getline(1, '$')
        let l:ft = matchstr(l:line, '^\s*\%(`\{3,}\|[~]\{3,}\)\s*\zs[^[:space:]`~]\+\ze')
        if !empty(l:ft) && l:ft !~# '^\d*$'
            let l:filetypes[l:ft] = 1
        endif
    endfor

    if !exists('b:mkd_known_filetypes')
        let b:mkd_known_filetypes = {}
    endif
    if !exists('b:mkd_included_filetypes')
        let b:mkd_included_filetypes = {}
    endif

    if !a:force && exists('b:mkd_last_refresh_tick') && b:mkd_last_refresh_tick ==# b:changedtick
        return
    endif
    if !a:force && (b:mkd_known_filetypes ==# l:filetypes || empty(l:filetypes))
        let b:mkd_last_refresh_tick = b:changedtick
        return
    endif

    let l:startgroup = 'mkdCodeStart'
    let l:endgroup = 'mkdCodeEnd'
    let l:concealends = has('conceal') && get(g:, 'vim_markdown_conceal', 1) && get(g:, 'vim_markdown_conceal_code_blocks', 1) ? ' concealends' : ''

    for l:ft in keys(l:filetypes)
        if a:force || !has_key(b:mkd_known_filetypes, l:ft)
            if has_key(s:filetype_dict, l:ft)
                let l:filetype = s:filetype_dict[l:ft]
            else
                let l:filetype = l:ft
            endif

            let l:group = 'mkdSnippet' . toupper(substitute(l:filetype, '[+-]', '_', 'g'))
            if !has_key(b:mkd_included_filetypes, l:filetype)
                let l:include = s:SyntaxInclude(l:filetype)
                let b:mkd_included_filetypes[l:filetype] = 1
            else
                let l:include = '@' . toupper(l:filetype)
            endif

            let l:ft_pat = escape(l:ft, '\.^$~[]')
            let l:command_backtick = 'syntax region %s matchgroup=%s start="^\s*`\{3,}\s*%s\%%(\s\+.*\)\?$" matchgroup=%s end="^\s*`\{3,}\s*$" keepend contains=%s%s'
            let l:command_tilde    = 'syntax region %s matchgroup=%s start="^\s*[~]\{3,}\s*%s\%%(\s\+.*\)\?$" matchgroup=%s end="^\s*[~]\{3,}\s*$" keepend contains=%s%s'

            execute printf(l:command_backtick, l:group, l:startgroup, l:ft_pat, l:endgroup, l:include, l:concealends)
            execute printf(l:command_tilde,    l:group, l:startgroup, l:ft_pat, l:endgroup, l:include, l:concealends)
            execute printf('syntax cluster mkdNonListItem add=%s', l:group)

            let b:mkd_known_filetypes[l:ft] = 1
        endif
    endfor

    " Included language syntax files can replace Markdown's synchronization
    " rules. Always parse from the beginning so a closing fence encountered
    " while scrolling backward cannot be mistaken for a new opener.
    syntax sync fromstart

    let b:mkd_last_refresh_tick = b:changedtick
endfunction

function! s:SyntaxInclude(filetype) abort
    let l:grouplistname = '@' . toupper(a:filetype)
    if exists('b:current_syntax')
        let l:syntax_save = b:current_syntax
        unlet b:current_syntax
    endif
    try
        execute 'syntax include' l:grouplistname 'syntax/' . a:filetype . '.vim'
        execute 'syntax include' l:grouplistname 'after/syntax/' . a:filetype . '.vim'
    catch /E484/
    endtry
    if exists('l:syntax_save')
        let b:current_syntax = l:syntax_save
    elseif exists('b:current_syntax')
        unlet b:current_syntax
    endif
    return l:grouplistname
endfunction

function! s:IsHighlightSourcesEnabledForBuffer() abort
    return &filetype =~# 'markdown' || get(b:, 'liquid_subtype', '') =~# 'markdown'
endfunction

function! s:MarkdownRefreshSyntax(force) abort
    if s:IsHighlightSourcesEnabledForBuffer() && line('$') > 1 && &syntax !=# 'OFF'
        call s:MarkdownHighlightSources(a:force)
    endif
endfunction

function! s:MarkdownClearSyntaxVariables() abort
    if s:IsHighlightSourcesEnabledForBuffer()
        unlet! b:mkd_included_filetypes
        unlet! b:mkd_known_filetypes
        unlet! b:mkd_last_refresh_tick
    endif
endfunction

function! s:MarkdownReloadSyntax() abort
    let l:syntax = &l:syntax
    call s:MarkdownClearSyntaxVariables()
    if exists('b:mkd_fence_cache_valid')
        let b:mkd_fence_cache_valid = v:false
    endif

    " Rebuild the syntax table before re-including fenced languages. Including
    " C++ repeatedly into the existing table accumulates nested regions and can
    " leak unrelated HTML/XML error groups into otherwise valid code.
    setlocal syntax=
    execute 'setlocal syntax=' . l:syntax

    call s:MarkdownRefreshSyntax(1)
endfunction

augroup Mkd
    autocmd! * <buffer>
    autocmd BufWinEnter <buffer> call s:MarkdownRefreshSyntax(1)
    autocmd FileChangedShellPost <buffer> call s:MarkdownReloadSyntax()
    autocmd TextChanged,TextChangedI <buffer> call s:MarkdownRefreshSyntax(0)
    autocmd BufUnload <buffer> call s:MarkdownClearSyntaxVariables()
augroup END
