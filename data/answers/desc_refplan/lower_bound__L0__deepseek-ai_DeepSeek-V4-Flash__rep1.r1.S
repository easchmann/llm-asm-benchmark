    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    testq   %rdx, %rdx
    jz      .Ldone

.Lkey_loop:
    # r10 = *keys
    movq    (%rcx), %r10

    # lo = 0, hi = n
    xorl    %r11d, %r11d
    movq    %rdi, %rax

.Lsearch_loop:
    cmpq    %r11, %rax
    jle     .Lstore

    # mid = lo + (hi - lo) / 2
    movq    %rax, %r9
    subq    %r11, %r9
    shrq    %r9
    addq    %r11, %r9

    # if sorted[mid] < key: lo = mid+1 else hi = mid
    movq    (%rsi,%r9,8), %r12
    cmpq    %r10, %r12
    jge     .Lset_hi
    leaq    1(%r11), %r11
    jmp     .Lsearch_loop

.Lset_hi:
    movq    %r9, %rax
    jmp     .Lsearch_loop

.Lstore:
    movq    %r11, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lkey_loop

.Ldone:
    ret
    .size lower_bound, .-lower_bound
