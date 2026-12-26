    .text
    .globl atax
    .type atax, @function
atax:
    # Arguments:
    #   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

    # tmp[i] = sum_j A[i*n+j] * x[j]
    movq    %rdx, %r10              # current row of A
    xorl    %eax, %eax              # i = 0

.Ltmp_outer:
    pxor    %xmm0, %xmm0            # accumulator = 0.0
    xorl    %r11d, %r11d            # j = 0

.Ltmp_inner:
    movsd   (%r10,%r11,8), %xmm1
    mulsd   (%rcx,%r11,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %r11
    cmpq    %rsi, %r11
    jb      .Ltmp_inner

    movsd   %xmm0, (%r9,%rax,8)
    leaq    (%r10,%rsi,8), %r10     # advance to next row
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltmp_outer

    # Initialize y to zero; its original contents are undefined.
    pxor    %xmm0, %xmm0
    xorl    %r11d, %r11d

.Lzero_y:
    movsd   %xmm0, (%r8,%r11,8)
    incq    %r11
    cmpq    %rsi, %r11
    jb      .Lzero_y

    # y[j] += A[i*n+j] * tmp[i], accumulating in row-major order.
    movq    %rdx, %r10              # reset to first row of A
    xorl    %eax, %eax              # i = 0

.Ly_outer:
    movsd   (%r9,%rax,8), %xmm2     # tmp[i]
    xorl    %r11d, %r11d            # j = 0

.Ly_inner:
    movsd   (%r10,%r11,8), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%r8,%r11,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8,%r11,8)
    incq    %r11
    cmpq    %rsi, %r11
    jb      .Ly_inner

    leaq    (%r10,%rsi,8), %r10     # advance to next row
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ly_outer

    ret
    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
