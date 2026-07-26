vim9script
# SPDX-FileCopyrightText: © 2022 Caleb Maclennan <caleb@alerque.com>
# SPDX-FileCopyrightText: © 2009 Benjamin D. Williams <benw@plasticboy.com>
# SPDX-License-Identifier: MIT

# Folding for Markdown headers, both styles (atx- and setex-)
# Place in:
#   $HOME/.vim/after/ftplugin/markdown.vim

def RebuildFenceCache(): void
  var ranges: list<list<number>> = []
  var maxlnum = line('$')
  var fence = ''
  var start = 0
  var in_front_matter = false
  var fm_start = 0
  var want_frontmatter = get(g:, 'vim_markdown_frontmatter', 0) != 0

  for i in range(1, maxlnum)
    var l = getline(i)

    # YAML front matter at start of file only.
    if want_frontmatter
      if !in_front_matter && fence ==# '' && i == 1 && l ==# '---'
        in_front_matter = true
        fm_start = i
        continue
      elseif in_front_matter
        if l ==# '---' && i > 1
          add(ranges, [fm_start, i])
          in_front_matter = false
          fm_start = 0
        endif
        continue
      endif
    endif

    # Fenced code blocks.
    if fence ==# ''
			if l =~# '^\s*\%(>\s*\)\?\(`\{3,}\|\~\{3,}\)'
				fence = matchstr(l, '\(`\{3,}\|\~\{3,}\)')
        start = i
      endif
    else
			if l =~# ('^\s*\%(>\s*\)\?' .. escape(fence, '\') .. '\s*$')
        add(ranges, [start, i])
        fence = ''
        start = 0
      endif
    endif
  endfor

  # Unterminated blocks extend to EOF.
  if in_front_matter
    add(ranges, [fm_start, maxlnum])
  endif
  if fence !=# ''
    add(ranges, [start, maxlnum])
  endif

  b:mkd_fence_ranges = ranges
  b:mkd_fence_cache_valid = true
enddef

def EnsureFenceCache(): void
  if !exists('b:mkd_fence_cache_valid') || !b:mkd_fence_cache_valid
    RebuildFenceCache()
  endif
enddef

def IsCodeLine(lnum: number): bool
  if lnum < 1 || lnum > line('$')
    return false
  endif

  EnsureFenceCache()

  for pair in b:mkd_fence_ranges
    var first = pair[0]
    var last = pair[1]

    if lnum < first
      return false
    endif
    if lnum <= last
      return true
    endif
  endfor

  return false
enddef

def HasFenceCandidate(buf: number, first: number, last: number): bool
  if first < 1 || last < first
    return false
  endif

  var hi = min([last, getbufinfo(buf)[0].linecount])
  if hi < first
    return false
  endif

  var lines = getbufline(buf, first, hi)
  var lnum = first

  for l in lines
		if l =~# '^\s*\%(>\s*\)\?\(`\{3,}\|\~\{3,}\)'
      return true
    endif
    if get(g:, 'vim_markdown_frontmatter', 0) != 0 && lnum == 1 && l ==# '---'
      return true
    endif
    lnum += 1
  endfor

  return false
enddef

def ChangeOverlapsExistingRange(start: number, old_end: number, added: number): bool
  if !exists('b:mkd_fence_ranges')
    return false
  endif

  var is_insertion = (added > 0 && old_end == start)

  for pair in b:mkd_fence_ranges
    var first = pair[0]
    var last = pair[1]

    if is_insertion
      # Inserted inside an existing fenced/frontmatter range.
      if start > first && start <= last
        return true
      endif
    else
      # Old changed interval is [start, old_end - 1].
      if max([start, first]) <= min([old_end - 1, last])
        return true
      endif
    endif
  endfor

  return false
enddef

def ShiftRangesAfterChange(start: number, old_end: number, added: number): void
  if !exists('b:mkd_fence_ranges')
    return
  endif

  var removed = old_end - start
  var delta = added - removed
  if delta == 0
    return
  endif

  var pivot = (old_end == start) ? start : old_end

  for idx in range(0, len(b:mkd_fence_ranges) - 1)
    var first = b:mkd_fence_ranges[idx][0]
    var last = b:mkd_fence_ranges[idx][1]
    if first >= pivot
      b:mkd_fence_ranges[idx] = [first + delta, last + delta]
    endif
  endfor
enddef

def FenceListener(buf: number, start: number, old_end: number, added: number, changes: list<any>): void
  if !exists('b:mkd_fence_cache_valid') || !b:mkd_fence_cache_valid
    return
  endif

  # Any change at the top can affect front matter semantics.
  if start <= 1
    b:mkd_fence_cache_valid = false
    return
  endif

  # If a change touches an existing fenced/frontmatter region, rebuild later.
  if ChangeOverlapsExistingRange(start, old_end, added)
    b:mkd_fence_cache_valid = false
    return
  endif

  # If newly inserted/changed text now looks like a fence, rebuild later.
  # Scan a small local region around the change in the *new* buffer.
  var scan_first = max([1, start - 1])
  var scan_last = min([line('$'), start + max([added, 1])])
  if HasFenceCandidate(buf, scan_first, scan_last)
    b:mkd_fence_cache_valid = false
    return
  endif

  # Otherwise the fence structure is unchanged; only line numbers may shift.
  ShiftRangesAfterChange(start, old_end, added)
enddef

def FoldexprMarkdown(lnum: number): any
  var l1 = getline(lnum)
  var is_code_cur = IsCodeLine(lnum)

  if get(g:, 'vim_markdown_folding_style_pythonic', 0) != 0
    if is_code_cur
      return (lnum == 1) ? '>1' : '='
    endif

    var l2 = getline(lnum + 1)
    var is_code_next = IsCodeLine(lnum + 1)

    if l2 =~# '^==\+\s*' && !is_code_next
      return '>0'
    elseif l2 =~# '^--\+\s*$' && !is_code_next
      return '>1'
    endif

    if l1 =~# '^#\+\s'
      return '>' .. matchend(l1, '^#\+')
    elseif lnum == 1
      return '>1'
    else
      return '='
    endif
  endif

  # Non-pythonic branch.
  var l0 = (lnum == 1) ? '' : getline(lnum - 1)
  if is_code_cur
    return '='
  endif

  var l2 = getline(lnum + 1)
  var is_code_next = IsCodeLine(lnum + 1)

  if l2 =~# '^==\+\s*' && !is_code_next
    return '>1'
  elseif l2 =~# '^--\+\s*$' && !is_code_next
    if get(g:, 'vim_markdown_folding_level', 1) >= 2
      return '>1'
    else
      return '>2'
    endif
  endif

  var folding_level = get(g:, 'vim_markdown_folding_level', 1)

  if l1 =~# '^#\+\s'
    if folding_level == 1 || matchend(l1, '^#\+') > folding_level
      if lnum == line('$')
        return matchend(l1, '^#\+') - 1
      else
        return -1
      endif
    else
      return 0
    endif
  endif

  var is_code_prev = IsCodeLine(lnum - 1)

  if l0 =~# '^#\+\s' && !is_code_prev
    return '>' .. matchend(l0, '^#\+')
  else
    return '='
  endif
enddef

def TruncateToDisplayWidth(text: string, max_width: number): string
  if max_width <= 0
    return ''
  endif

  var truncated = ''
  var index = 0
  var char_count = strchars(text)

  while index < char_count
    var candidate = truncated .. strcharpart(text, index, 1)
    if strdisplaywidth(candidate) > max_width
      break
    endif
    truncated = candidate
    index += 1
  endwhile

  return truncated
enddef

def FoldtextMarkdown(): string
  var l = getline(v:foldstart)
  var has_numbers = (&number || &relativenumber) ? 1 : 0
  var nucolwidth = &foldcolumn + has_numbers * &numberwidth
  var windowwidth = winwidth(0) - nucolwidth - 6
  var foldedlinecount = v:foldend - v:foldstart
  var foldedlinecount_width = strdisplaywidth(string(foldedlinecount))
  l = TruncateToDisplayWidth(l, windowwidth - 2 - foldedlinecount_width)
  l = substitute(l, '\%("""\|''''''\)', '', '')
  var fillcharcount = max([
    0,
    windowwidth - strdisplaywidth(l) - foldedlinecount_width + 1,
  ])
  return l .. ' ' .. repeat('-', fillcharcount) .. ' ' .. foldedlinecount
enddef

def SetupMarkdownFoldingDefaults(): void
  if get(g:, 'vim_markdown_folding_disabled', 0) != 0
    return
  endif

  # Only set defaults. If you change them later, they stay changed.
  if &l:foldmethod ==# 'manual'
    &l:foldmethod = 'expr'
    &l:foldexpr = 's:FoldexprMarkdown(v:lnum)'
  endif

  if get(g:, 'vim_markdown_folding_style_pythonic', 0) != 0
    if get(g:, 'vim_markdown_override_foldtext', 1) != 0
      if &l:foldtext ==# 'foldtext()'
        &l:foldtext = 's:FoldtextMarkdown()'
      endif
    endif
    &l:foldlevel = get(g:, 'vim_markdown_folding_level', 1)
  endif
enddef

def SetupMarkdownFenceListener(): void
  if exists('b:mkd_fence_listener_id') && b:mkd_fence_listener_id > 0
    return
  endif

  RebuildFenceCache()
  b:mkd_fence_listener_id = listener_add(FenceListener, bufnr())
enddef

SetupMarkdownFoldingDefaults()
SetupMarkdownFenceListener()
