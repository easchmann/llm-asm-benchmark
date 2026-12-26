    .text
    .globl fwd_bwd_apply
    .type fwd_bwd_apply, @function

fwd_bwd_apply:
    # Arguments:
    #   rdi = w, rsi = g, rdx = M, rcx = cols
    #   r8  = h, r9  = z, 8(%rsp) = rows
    movq    8(%rsp), %r10

    # Zero g before accumulating the matrix-vector product.
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r10, %r11
    andq    $-4, %r11
    xorl    %eax, %eax
    testq   %r11, %r11
    jz      .Lzero_scalar

.Lzero_vector:
    vmovupd %ymm0, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lzero_vector

.Lzero_scalar:
    cmpq    %r10, %rax
    jae     .Lcolumn_loop
    movq    $0, (%rsi,%rax,8)
    incq    %rax
    jmp     .Lzero_scalar

    # Process one matrix column at a time.  Each column contributes to g
    # and produces one element of h.
.Lcolumn_loop:
    vbroadcastsd (%rdi), %ymm5
    vxorpd  %ymm0, %ymm0, %ymm0       # vector dot-product accumulator

    movq    %r10, %r11
    andq    $-4, %r11
    xorl    %eax, %eax
    testq   %r11, %r11
    jz      .Lreduce_dot

.Lrow_vector:
    vmovupd (%rdx,%rax,8), %ymm1      # four elements of M
    vmovupd (%r9,%rax,8), %ymm2       # corresponding elements of z

    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0       # accumulate M^T z

    vmulpd  %ymm5, %ymm1, %ymm1
    vaddpd  (%rsi,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)      # g += M[:,j] * w[j]

    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lrow_vector

.Lreduce_dot:
    # Horizontally sum the four lanes of the dot-product accumulator.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Handle the remaining zero to three rows.
    cmpq    %r10, %rax
    jae     .Lstore_h

.Lrow_scalar:
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  %xmm5, %xmm1, %xmm2
    vaddsd  (%rsi,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)

    vmulsd  (%r9,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    cmpq    %r10, %rax
    jb      .Lrow_scalar

.Lstore_h:
    vmovsd  %xmm0, (%r8)

    addq    $8, %rdi                  # next w[j]
    addq    $8, %r8                   # next h[j]
    leaq    (%rdx,%r10,8), %rdx       # next matrix column
    decq    %rcx
    jne     .Lcolumn_loop

    vzeroupper
    ret

    .size fwd_bwd_apply, .-fwd_bwd_apply
    .section .note.GNU-stack,"",@progbits
