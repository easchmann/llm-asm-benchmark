    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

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
    # r11 = lo, rax = hi
    movq %rax, %r9             # r9 = hi
    subq %r11, %r9             # r9 = hi - lo
    shrq $1, %r9               # r9 = (hi - lo) / 2
    addq %r11, %r9             # r9 = mid = lo + (hi - lo)/2

    # Save hi (rax) on stack, load sorted[mid] into rax
    pushq %rax
    movq (%rsi, %r9, 8), %rax  # rax = sorted[mid]
    cmpq %r10, %rax            # rax - r10, i.e., sorted[mid] - key
    popq %rax                  # restore hi to rax

    jl .go_lo                  # if sorted[mid] < key, go_lo
    # else: hi = mid
    movq %r9, %rax
    jmp .search_loop

.go_lo:
    # lo = mid + 1
    incq %r9
    movq %r9, %r11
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
