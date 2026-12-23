    .text
    .globl  cross_accumulate
    .type   cross_accumulate, @function
    .p2align 4

cross_accumulate:
    # Arguments:
    #   rdi = b, rsi = v, rdx = n, rcx = K, r8 = u, r9 = c
    #
    # Process one column j at a time.  Besides updating u with b[j]*K[:,j],
    # accumulate dot(K[:,j], c), which is the j-th element of K^T*c.

    movq    %rdx, %rax
    andq    $-4, %rax              # rax = n rounded down to a multiple of 4
    xorl    %r11d, %r11d           # r11 = j

.Lcolumn_loop:
    vbroadcastsd (%rdi,%r11,8), %ymm0   # b[j]
    vxorpd  %ymm1, %ymm1, %ymm1         # four partial dot-product sums
    xorl    %r10d, %r10d                # r10 = i

    cmpq    %rax, %r10
    jae     .Lreduce_sum

    .p2align 4
.Lvector_loop:
    vmovupd (%rcx,%r10,8), %ymm2        # K[i..i+3,j]

    # u[i..i+3] += K[i..i+3,j] * b[j]
    vmulpd  %ymm0, %ymm2, %ymm3
    vmovupd (%r8,%r10,8), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%r10,8)

    # Accumulate dot(K[:,j], c).
    vmovupd (%r9,%r10,8), %ymm4
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $4, %r10
    cmpq    %rax, %r10
    jb      .Lvector_loop

.Lreduce_sum:
    # Reduce the four vector partial sums to the low scalar of xmm1.
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    cmpq    %rdx, %r10
    jae     .Lstore_v

.Lscalar_tail:
    vmovsd  (%rcx,%r10,8), %xmm2       # K[i,j]

    vmulsd  %xmm0, %xmm2, %xmm3
    vaddsd  (%r8,%r10,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%r10,8)

    vmulsd  (%r9,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    incq    %r10
    cmpq    %rdx, %r10
    jb      .Lscalar_tail

.Lstore_v:
    vaddsd  (%rsi,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%r11,8)

    leaq    (%rcx,%rdx,8), %rcx         # Advance to the next K column
    incq    %r11
    cmpq    %rdx, %r11
    jb      .Lcolumn_loop

    vzeroupper
    ret

    .size   cross_accumulate, .-cross_accumulate
    .section .note.GNU-stack,"",@progbits
