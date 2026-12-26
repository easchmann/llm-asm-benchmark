.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq %rdx, %rdx
    jz 1f

.outer_loop:
    # Load current key
    movq (%rcx), %r10
    # Binary search: lo = 0, hi = n
    # Use %r11 = lo, %rax = hi, %r9 = mid
    xorq %r11, %r11        # lo = 0
    movq %rdi, %rax        # hi = n

    .binary_search:
    cmpq %r11, %rax        # lo < hi ?
    jge .done_search
    # mid = (lo + hi) >> 1
    lea  (%r11, %rax), %r9   # r9 = lo + hi
    shrq $1, %r9             # r9 = mid
    # Check if sorted[mid] < key
    # sorted + 8 * mid
    movq (%rsi, %r9, 8), %r12
    cmpq %r12, %r10         # compare key with sorted[mid]
    jle .go_left            # key <= sorted[mid] -> go left (hi = mid)
    # sorted[mid] < key -> go right (lo = mid + 1)
    lea  1(%r9), %r11       # lo = mid + 1
    jmp .binary_search

    .go_left:
    movq %r9, %rax          # hi = mid
    jmp .binary_search

    .done_search:
    # result is lo in %r11
    movq %r11, (%r8)
    # Advance pointers
    addq $8, %rcx
    addq $8, %r8
    decq %rdx
    jnz .outer_loop

1:
    ret
.size lower_bound, .-lower_bound
