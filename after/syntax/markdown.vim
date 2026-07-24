" Stable fenced-code handling for Markdown notes and inline.vim.
"
" This is an after/syntax override so plugin updates do not replace it.

" Parsing from the beginning prevents Markdown formatting from leaking into a
" fence when Vim redraws or starts highlighting in the middle of a long block.
syntax sync fromstart

" Define these after the main Markdown syntax so fenced blocks take priority
" over emphasis, headings, links, and other inline Markdown regions.
"
" Backtick info strings may contain anything except another backtick.
syntax region mkdFencedCode
      \ matchgroup=mkdCodeDelimiter
      \ start=/^[ \t]*\z(`\{3,}\)[^`]*$/
      \ end=/^[ \t]*\z1`*[ \t]*$/
      \ keepend
      \ containedin=mkdNonListItemBlock,mkdListItemLine

" Tilde fences permit arbitrary info strings.
syntax region mkdFencedCode
      \ matchgroup=mkdCodeDelimiter
      \ start=/^[ \t]*\z(\~\{3,}\).*$/
      \ end=/^[ \t]*\z1\~*[ \t]*$/
      \ keepend
      \ containedin=mkdNonListItemBlock,mkdListItemLine

" Fences nested inside one or more blockquote markers.
syntax region mkdQuotedFencedCode
      \ matchgroup=mkdCodeDelimiter
      \ start=/^[ \t]*\%([>][ \t]*\)\+\z(`\{3,}\)[^`]*$/
      \ end=/^[ \t]*\%([>][ \t]*\)\+\z1`*[ \t]*$/
      \ keepend
      \ extend
      \ containedin=mkdBlockquote

syntax region mkdQuotedFencedCode
      \ matchgroup=mkdCodeDelimiter
      \ start=/^[ \t]*\%([>][ \t]*\)\+\z(\~\{3,}\).*$/
      \ end=/^[ \t]*\%([>][ \t]*\)\+\z1\~*[ \t]*$/
      \ keepend
      \ extend
      \ containedin=mkdBlockquote

highlight default link mkdFencedCode mkdCode
highlight default link mkdQuotedFencedCode mkdCode
