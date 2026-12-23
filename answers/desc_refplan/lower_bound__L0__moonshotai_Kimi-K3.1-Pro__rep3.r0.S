    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

.Lkey_loop:
    movq    (%rcx), %r10        # r10 = current key
    xorl    %r11d, %r11d        # lo = 0
    movq    %rdi, %rax          # hi = n

.Lsearch_loop:
    cmpq    %rax, %r11
    jge     .Lsearch_done       # signed lo >= hi

    movq    %rax, %r9
    subq    %r11, %r9           # hi - lo
    shrq    $1, %r9
    addq    %r11, %r9           # mid = lo + (hi - lo) / 2

    cmpq    %r10, (%rsi,%r9,8)  # compare sorted[mid] with key
    jge     .Lset_hi            # sorted[mid] >= key

    leaq    1(%r9), %r11        # lo = mid + 1
    jmp     .Lsearch_loop

.Lset_hi:
    movq    %r9, %rax           # hi = mid
    jmp     .Lsearch_loop

.Lsearch_done:
    movq    %r11, (%r8)         # idx[t] = lo
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lkey_loop

    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
