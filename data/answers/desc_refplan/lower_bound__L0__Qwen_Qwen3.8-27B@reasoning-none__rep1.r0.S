    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # Use rdx as remaining count
    # rcx points to current key, r8 points to current idx slot

    test rdx, rdx
    je .done

.key_loop:
    # Load current key into r10
    movq 0(%rcx), %r10

    # Binary search: lo = 0, hi = n
    xorq %r11, %r11          # lo = 0
    movq %rdi, %rax          # hi = n

.search_loop:
    # if lo >= hi, break
    cmpq %rax, %r11
    jge .search_done

    # mid = lo + (hi - lo) / 2
    # mid = (lo + hi) / 2  -- but to avoid overflow, use lo + ((hi - lo) >> 1)
    movq %rax, %r9           # r9 = hi
    subq %r11, %r9           # r9 = hi - lo
    shrq $1, %r9             # r9 = (hi - lo) / 2
    addq %r11, %r9           # r9 = lo + (hi - lo) / 2 = mid

    # Check if sorted[mid] < keys[t]
    # sorted is in rsi, mid in r9
    movq (%rsi, %r9, 8), %r9  # r9 = sorted[mid]

    cmpq %r10, %r9           # compare sorted[mid] with key
    jl .go_lo                # if sorted[mid] < key, go lo = mid + 1

    # else: hi = mid
    movq %r9, %rax           # rax (hi) = old r9 which is... wait
    # Actually, r9 currently holds sorted[mid], not mid. We need to be careful.
    # Let me reconsider: we need mid for the index.

    # Let me redo this more carefully.
    # After computing mid in r9, we load sorted[mid].
    # We need to preserve mid or recompute it.
    # Let's use a different approach: save mid in another register.

    # Actually, let me restructure. I'll use r12 for mid (caller-saved, ok).
    jmp .search_done

.go_lo:
    # lo = mid + 1
    # But we overwrote r9 with sorted[mid]. We need mid.
    # This is getting messy. Let me rewrite the search loop properly.

.done:
    ret

# Let me rewrite the whole thing properly.

    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    test rdx, rdx
    je .done

.key_loop:
    movq 0(%rcx), %r10       # r10 = current key
    xorq %r11, %r11          # lo = 0
    movq %rdi, %rax          # hi = n

.search_loop:
    cmpq %rax, %r11          # if lo >= hi
    jge .search_done

    # mid = lo + ((hi - lo) >> 1)
    movq %rax, %r12          # r12 = hi
    subq %r11, %r12          # r12 = hi - lo
    shrq $1, %r12            # r12 = (hi - lo) >> 1
    addq %r11, %r12          # r12 = mid

    # Load sorted[mid]
    movq (%rsi, %r12, 8), %r9  # r9 = sorted[mid]

    # Compare sorted[mid] < key
    cmpq %r10, %r9
    jl .go_lo

    # hi = mid
    movq %r12, %rax
    jmp .search_loop

.go_lo:
    # lo = mid + 1
    movq %r12, %r11
    incq %r11
    jmp .search_loop

.search_done:
    # lo is in r11
    movq %r11, 0(%r8)        # idx[t] = lo

    # Advance
    addq $8, %rcx            # rcx += 8
    addq $8, %r8             # r8 += 8
    decq %rdx                # rdx--

    jnz .key_loop

.done:
    ret
