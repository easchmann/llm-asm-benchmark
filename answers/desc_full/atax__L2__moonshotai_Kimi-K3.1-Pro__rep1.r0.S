    .text
    .globl atax
    .type atax, @function
atax:
    # Arguments:
    #   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    pushq   %r12
    movq    %rdx, %r12              # Preserve the original address of A.

    # rax = n rounded down to a multiple of four.
    movq    %rsi, %rax
    andq    $-4, %rax

    # Compute tmp[i] = sum_j A[i*n+j] * x[j].
    xorl    %r10d, %r10d            # i = 0
.Ltmp_row:
    vxorpd  %ymm0, %ymm0, %ymm0     # Four vector accumulators.
    xorl    %r11d, %r11d            # j = 0

.Ltmp_vector:
    cmpq    %rax, %r11
    jae     .Ltmp_reduce
    vmovupd (%rdx,%r11,8), %ymm1
    vmulpd  (%rcx,%r11,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r11
    jmp     .Ltmp_vector

.Ltmp_reduce:
    # Reduce the four double-precision lanes to one scalar.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ltmp_tail:
    cmpq    %rsi, %r11
    jae     .Ltmp_store
    vmovsd  (%rdx,%r11,8), %xmm1
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    jmp     .Ltmp_tail

.Ltmp_store:
    vmovsd  %xmm0, (%r9,%r10,8)
    leaq    (%rdx,%rsi,8), %rdx     # Advance to the next row of A.
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Ltmp_row

    # y is output-only, so initialize every element to zero.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d            # j = 0

.Lzero_vector:
    cmpq    %rax, %r10
    jae     .Lzero_tail
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lzero_vector

.Lzero_tail:
    cmpq    %rsi, %r10
    jae     .Ly_initialize
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     .Lzero_tail

    # Accumulate y[j] += A[i*n+j] * tmp[i], processing rows in order.
.Ly_initialize:
    movq    %r12, %rdx              # Restart at A[0].
    xorl    %r10d, %r10d            # i = 0

.Ly_row:
    vbroadcastsd (%r9,%r10,8), %ymm2
    xorl    %r11d, %r11d            # j = 0

.Ly_vector:
    cmpq    %rax, %r11
    jae     .Ly_tail
    vmovupd (%rdx,%r11,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vmovupd (%r8,%r11,8), %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r11,8)
    addq    $4, %r11
    jmp     .Ly_vector

.Ly_tail:
    cmpq    %rsi, %r11
    jae     .Ly_next_row
    vmovsd  (%rdx,%r11,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%r8,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r11,8)
    incq    %r11
    jmp     .Ly_tail

.Ly_next_row:
    leaq    (%rdx,%rsi,8), %rdx
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Ly_row

    vzeroupper
    popq    %r12
    ret
    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
