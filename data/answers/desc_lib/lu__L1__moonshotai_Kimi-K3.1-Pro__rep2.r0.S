    .text
    .globl lu
    .type lu, @function

lu:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # A
    movq    %rdx, %r14          # ipiv
    xorl    %ebx, %ebx          # info = 0
    xorl    %r15d, %r15d        # k = 0

.Lcolumn_loop:
    cmpq    %r12, %r15
    jge     .Ldone

    # r8 = &A[k][0], r9 = &A[k][k], r10 = row stride in bytes
    movq    %r15, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r8
    leaq    (%r8,%r15,8), %r9
    leaq    (,%r12,8), %r10

    # Find the pivot.  Strictly greater comparisons preserve the
    # smallest row index when several entries have the same magnitude.
    movq    %r15, %rbp          # p = k
    movsd   (%r9), %xmm0
    andpd   .Labs_mask(%rip), %xmm0

    leaq    1(%r15), %r11       # i = k + 1
    leaq    (%r9,%r10), %rdx    # &A[i][k]
    cmpq    %r12, %r11
    jge     .Lpivot_done

.Lpivot_loop:
    movsd   (%rdx), %xmm1
    andpd   .Labs_mask(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    ja      .Lpivot_take

.Lpivot_advance:
    addq    %r10, %rdx
    incq    %r11
    cmpq    %r12, %r11
    jl      .Lpivot_loop
    jmp     .Lpivot_done

.Lpivot_take:
    movq    %r11, %rbp
    movsd   %xmm1, %xmm0
    jmp     .Lpivot_advance

.Lpivot_done:
    movq    %rbp, (%r14,%r15,8) # ipiv[k] = p

    # rcx = &A[p][0], xmm1 = A[p][k]
    movq    %rbp, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rcx
    movsd   (%rcx,%r15,8), %xmm1

    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jp      .Lpivot_nonzero     # NaN is nonzero, as in a C != test
    jne     .Lpivot_nonzero

    # Zero pivot: record only the first singular column.
    testq   %rbx, %rbx
    jne     .Lupdate
    leaq    1(%r15), %rbx
    jmp     .Lupdate

.Lpivot_nonzero:
    # Swap complete rows k and p, two doubles at a time where possible.
    cmpq    %r15, %rbp
    je      .Lafter_row_swap

    xorl    %edx, %edx          # j = 0

.Lswap_pair_test:
    leaq    2(%rdx), %rax
    cmpq    %r12, %rax
    jg      .Lswap_scalar_test

    movupd  (%r8,%rdx,8), %xmm0
    movupd  (%rcx,%rdx,8), %xmm1
    movupd  %xmm1, (%r8,%rdx,8)
    movupd  %xmm0, (%rcx,%rdx,8)
    addq    $2, %rdx
    jmp     .Lswap_pair_test

.Lswap_scalar_test:
    cmpq    %r12, %rdx
    jge     .Lafter_row_swap

.Lswap_scalar_loop:
    movsd   (%r8,%rdx,8), %xmm0
    movsd   (%rcx,%rdx,8), %xmm1
    movsd   %xmm1, (%r8,%rdx,8)
    movsd   %xmm0, (%rcx,%rdx,8)
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .Lswap_scalar_loop

.Lafter_row_swap:
    # Divide entries below the pivot by the new A[k][k].
    movsd   (%r8,%r15,8), %xmm1
    leaq    1(%r15), %r11
    leaq    (%r9,%r10), %rdx
    cmpq    %r12, %r11
    jge     .Lupdate

.Lnormalize_loop:
    movsd   (%rdx), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx)
    addq    %r10, %rdx
    incq    %r11
    cmpq    %r12, %r11
    jl      .Lnormalize_loop

.Lupdate:
    # Trailing-matrix update.  rcx is the current row-i base pointer.
    leaq    1(%r15), %r11
    cmpq    %r12, %r11
    jge     .Lcolumn_done
    leaq    (%r8,%r10), %rcx

.Lupdate_row_loop:
    movsd   (%rcx,%r15,8), %xmm2
    unpcklpd %xmm2, %xmm2       # replicate A[i][k] in both lanes
    leaq    1(%r15), %rdx       # j = k + 1

.Lupdate_pair_test:
    leaq    2(%rdx), %rax
    cmpq    %r12, %rax
    jg      .Lupdate_scalar_test

    movupd  (%r8,%rdx,8), %xmm0
    mulpd   %xmm2, %xmm0
    movupd  (%rcx,%rdx,8), %xmm1
    subpd   %xmm0, %xmm1
    movupd  %xmm1, (%rcx,%rdx,8)
    addq    $2, %rdx
    jmp     .Lupdate_pair_test

.Lupdate_scalar_test:
    cmpq    %r12, %rdx
    jge     .Lupdate_next_row

.Lupdate_scalar_loop:
    movsd   (%r8,%rdx,8), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%rcx,%rdx,8), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx,%rdx,8)
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .Lupdate_scalar_loop

.Lupdate_next_row:
    addq    %r10, %rcx
    incq    %r11
    cmpq    %r12, %r11
    jl      .Lupdate_row_loop

.Lcolumn_done:
    incq    %r15
    jmp     .Lcolumn_loop

.Ldone:
    movq    %rbx, %rax

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size lu, .-lu

    .section .rodata
    .p2align 4
.Labs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
