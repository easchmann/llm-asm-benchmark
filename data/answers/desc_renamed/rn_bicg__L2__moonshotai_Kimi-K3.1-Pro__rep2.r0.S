    .text
    .globl fwd_bwd_apply
    .type fwd_bwd_apply, @function
fwd_bwd_apply:
    # Arguments:
    #   rdi = w, rsi = g, rdx = M, rcx = cols
    #   r8  = h, r9  = z, 8(%rsp) = rows
    movq    8(%rsp), %r10

    pushq   %r12
    pushq   %r13
    pushq   %r14

    # r11 = number of rows handled by four-wide vector loops.
    movq    %r10, %r11
    andq    $-4, %r11

    # Initialize g to zero.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Lzero_vector_test:
    cmpq    %r11, %rax
    jae     .Lzero_tail
    vmovupd %ymm0, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vector_test

.Lzero_tail:
    cmpq    %r10, %rax
    jae     .Lcolumn_loop
    vmovsd  %xmm0, (%rsi,%rax,8)
    incq    %rax
    jmp     .Lzero_tail

    # Process one matrix column at a time.  In addition to updating g,
    # accumulate the dot product of that column with z for h.
.Lcolumn_loop:
    vbroadcastsd (%rdi), %ymm0       # Current w[j]
    vxorpd  %ymm1, %ymm1, %ymm1      # Vector accumulator for h[j]

    movq    %rdx, %r12               # Current M element
    movq    %rsi, %r13               # Current g element
    movq    %r9, %r14                # Current z element
    xorl    %eax, %eax               # Row index

.Lcolumn_vector_test:
    cmpq    %r11, %rax
    jae     .Lreduce_h

    vmovupd (%r12), %ymm2            # Four elements of M
    vmovupd (%r13), %ymm4
    vmulpd  %ymm0, %ymm2, %ymm3
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r13)            # g += M[:,j] * w[j]

    vmovupd (%r14), %ymm4
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1      # Dot-product accumulator

    addq    $32, %r12
    addq    $32, %r13
    addq    $32, %r14
    addq    $4, %rax
    jmp     .Lcolumn_vector_test

.Lreduce_h:
    # Reduce the four double-precision lanes to a scalar in xmm1.
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

.Lcolumn_tail:
    cmpq    %r10, %rax
    jae     .Lstore_h

    vmovsd  (%r12), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm3
    vmovsd  (%r13), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13)

    vmovsd  (%r14), %xmm4
    vmulsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    addq    $8, %r12
    addq    $8, %r13
    addq    $8, %r14
    incq    %rax
    jmp     .Lcolumn_tail

.Lstore_h:
    vmovsd  %xmm1, (%r8)

    # Advance to the next column and the next w/h elements.
    leaq    (%rdx,%r10,8), %rdx
    addq    $8, %rdi
    addq    $8, %r8
    decq    %rcx
    jnz     .Lcolumn_loop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size fwd_bwd_apply, .-fwd_bwd_apply
    .section .note.GNU-stack,"",@progbits
