    .text
    .globl fwd_bwd_apply
    .type fwd_bwd_apply, @function
fwd_bwd_apply:
    # Arguments:
    #   rdi = w, rsi = g, rdx = M, rcx = cols
    #   r8  = h, r9  = z, 8(%rsp) = rows
    movq    8(%rsp), %r10

    # Initialize g to zero. rax is a byte offset, and r11 a loop count.
    xorl    %eax, %eax
    movq    %r10, %r11
    shrq    $2, %r11
    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %r11, %r11
    je      .Lzero_tail_setup

.Lzero_vectors:
    vmovupd %ymm0, (%rsi,%rax)
    addq    $32, %rax
    decq    %r11
    jne     .Lzero_vectors

.Lzero_tail_setup:
    movq    %r10, %r11
    andq    $3, %r11
    je      .Lcolumn_loop

.Lzero_tail:
    vmovsd  %xmm0, (%rsi,%rax)
    addq    $8, %rax
    decq    %r11
    jne     .Lzero_tail

    # Process one column at a time. For column j:
    #   g[i] += M[j*rows+i] * w[j]
    #   h[j]  = sum_i M[j*rows+i] * z[i]
.Lcolumn_loop:
    vbroadcastsd (%rdi), %ymm0       # w[j] in all four lanes
    vxorpd  %ymm4, %ymm4, %ymm4      # vector portion of h[j]
    vxorpd  %xmm5, %xmm5, %xmm5      # scalar tail portion of h[j]

    xorl    %eax, %eax
    movq    %r10, %r11
    shrq    $2, %r11
    testq   %r11, %r11
    je      .Lcolumn_tail_setup

.Lcolumn_vectors:
    vmovupd (%rdx,%rax), %ymm1       # four elements of M column
    vmovupd (%rsi,%rax), %ymm2       # four elements of g

    vmulpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax)

    vmovupd (%r9,%rax), %ymm2        # four elements of z
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4

    addq    $32, %rax
    decq    %r11
    jne     .Lcolumn_vectors

.Lcolumn_tail_setup:
    movq    %r10, %r11
    andq    $3, %r11
    je      .Lreduce_h

.Lcolumn_tail:
    vmovsd  (%rdx,%rax), %xmm1
    vmovsd  (%rsi,%rax), %xmm2

    vmulsd  %xmm0, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rax)

    vmulsd  (%r9,%rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5

    addq    $8, %rax
    decq    %r11
    jne     .Lcolumn_tail

.Lreduce_h:
    # Sum the four lanes of ymm4, then add the scalar tail sum.
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8)

    # Advance w and h by one element and M by one complete column.
    addq    $8, %rdi
    addq    $8, %r8
    movq    %r10, %r11
    shlq    $3, %r11
    addq    %r11, %rdx

    decq    %rcx
    jne     .Lcolumn_loop

    vzeroupper
    ret

    .size fwd_bwd_apply, .-fwd_bwd_apply
    .section .note.GNU-stack,"",@progbits
