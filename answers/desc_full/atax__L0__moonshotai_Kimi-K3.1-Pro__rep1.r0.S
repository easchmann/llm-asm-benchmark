    .text
    .p2align 4
    .globl atax
    .type atax, @function
atax:
    # Arguments:
    #   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    #
    # rdx advances to the current matrix row, r9 advances through tmp,
    # and rdi is used as the remaining-row counter.

    # y[0:n] = 0.0
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
    movq    %rsi, %r10
    andq    $-4, %r10                 # n rounded down to a multiple of 4

.Lzero_y_4:
    cmpq    %r10, %rax
    jae     .Lzero_y_scalar
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_y_4

.Lzero_y_scalar:
    cmpq    %rsi, %rax
    jae     .Lrow
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero_y_scalar

    .p2align 4
.Lrow:
    # Compute one dot product.  Four accumulators are used for the
    # main 16-element loop to hide floating-point addition latency.
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorl    %eax, %eax                # j
    movq    %rsi, %r10
    andq    $-16, %r10                # limit for 16-element blocks
    movq    %rsi, %r11
    andq    $-4, %r11                 # limit for 4-element blocks

.Ldot_16:
    cmpq    %r10, %rax
    jae     .Ldot_merge

    vmovupd (%rdx,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rdx,%rax,8), %ymm4
    vmulpd  32(%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%rdx,%rax,8), %ymm4
    vmulpd  64(%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%rdx,%rax,8), %ymm4
    vmulpd  96(%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $16, %rax
    jmp     .Ldot_16

.Ldot_merge:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

.Ldot_4:
    cmpq    %r11, %rax
    jae     .Ldot_reduce
    vmovupd (%rdx,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Ldot_4

.Ldot_reduce:
    # Reduce the four vector lanes to one scalar in xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_scalar:
    cmpq    %rsi, %rax
    jae     .Lhave_tmp
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ldot_scalar

.Lhave_tmp:
    vmovsd  %xmm0, (%r9)
    vbroadcastsd (%r9), %ymm2         # four copies of tmp[i]
    xorl    %eax, %eax                # j = 0 for the y update

.Lupdate_4:
    cmpq    %r11, %rax
    jae     .Lupdate_scalar
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lupdate_4

.Lupdate_scalar:
    cmpq    %rsi, %rax
    jae     .Lrow_done
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lupdate_scalar

.Lrow_done:
    leaq    (%rdx,%rsi,8), %rdx        # advance A by one row
    addq    $8, %r9                   # next tmp element
    decq    %rdi
    jne     .Lrow

    vzeroupper
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
