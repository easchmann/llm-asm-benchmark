    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # We will use:
    #   rdx = remaining count of keys
    #   rcx = pointer to current key (advances)
    #   r8  = pointer to current idx slot (advances)
    #   r10 = current key value
    #   r11 = lo
    #   rax = hi
    #   r12 = mid (temporary)
    #   r9  = sorted[mid] (temporary)

    # Check if q == 0
    testq %rdx, %rdx
    je .done

.key_loop:
    # Load current key
    movq (%rcx), %r10          # r10 = keys[t]

    # Initialize binary search
    xorq %r11, %r11            # lo = 0
    movq %rdi, %rax            # hi = n

.search_loop:
    # Check if lo < hi
    cmpq %rax, %r11            # compare hi with lo
    jge .search_done           # if lo >= hi, done

    # mid = lo + ((hi - lo) >> 1)
    movq %rax, %r12            # r12 = hi
    subq %r11, %r12            # r12 = hi - lo
    shrq $1, %r12              # r12 = (hi - lo) / 2
    addq %r11, %r12            # r12 = mid = lo + (hi - lo)/2

    # Load sorted[mid]
    movq (%rsi, %r12, 8), %r9  # r9 = sorted[mid]

    # Compare sorted[mid] < key
    cmpq %r10, %r9             # compare r9 (sorted[mid]) with r10 (key)
    jl .go_lo                  # if sorted[mid] < key, go to .go_lo

    # Otherwise: hi = mid
    movq %r12, %rax            # hi = mid
    jmp .search_loop

.go_lo:
    # lo = mid + 1
    incq %r12                  # r12 = mid + 1
    movq %r12, %r11            # lo = mid + 1
    jmp .search_loop

.search_done:
    # r11 = lo = lower_bound index
    movq %r11, (%r8)           # idx[t] = lo

    # Advance pointers and count
    addq $8, %rcx              # rcx += 8 (next key)
    addq $8, %r8               # r8 += 8 (next idx slot)
    decq %rdx                  # rdx--

    jnz .key_loop

.done:
    ret

    .size lower_bound, .-lower_bound
