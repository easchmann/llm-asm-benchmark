    .text
    .globl  bicg
    .type   bicg, @function

bicg:
    # Arguments:
    #   rdi = m, rsi = n, rdx = A, rcx = s
    #   r8 = q, r9 = p, 8(%rsp) = r

    movq    %rdi, %r10              # r10 = m
    movq    %rsi, %r11              # r11 = number of rows remaining
    movq    8(%rsp), %rdi           # rdi = current element of r

    # Set all m elements of s to zero.
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rcx, %rsi              # rsi = current s pointer
    movq    %r10, %rax              # rax = elements remaining
    cmpq    $4, %rax
    jb      .Lzero_tail

.Lzero_vector_loop:
    vmovups %ymm0, (%rsi)
    addq    $32, %rsi
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lzero_vector_loop

.Lzero_tail:
    testq   %rax, %rax
    je      .Lzero_done

.Lzero_scalar_loop:
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rax
    jne     .Lzero_scalar_loop

.Lzero_done:
    .p2align 4
.Lrow_loop:
    # ymm0 holds four partial sums for q[i].
    # xmm5 holds the sum of the scalar tail, if any.
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm5, %xmm5, %xmm5
    vbroadcastsd (%rdi), %ymm3       # r[i] in all four lanes

    xorl    %esi, %esi               # rsi = column index j
    movq    %r10, %rax
    andq    $-4, %rax                # end of the four-wide part
    testq   %rax, %rax
    je      .Lrow_scalar_tail

    .p2align 4
.Lrow_vector_loop:
    # Load A[i][j..j+3] and p[j..j+3], and accumulate q[i].
    vmovups (%rdx,%rsi,8), %ymm1
    vmovups (%r9,%rsi,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # s[j..j+3] += r[i] * A[i][j..j+3]
    vmovups (%rcx,%rsi,8), %ymm4
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    vmovups %ymm4, (%rcx,%rsi,8)

    addq    $4, %rsi
    cmpq    %rax, %rsi
    jb      .Lrow_vector_loop

.Lrow_scalar_tail:
    cmpq    %r10, %rsi
    jae     .Lrow_finish

    .p2align 4
.Lrow_scalar_loop:
    vmovsd  (%rdx,%rsi,8), %xmm1

    # Scalar-tail contribution to q[i].
    vmulsd  (%r9,%rsi,8), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5

    # Scalar-tail update of s[j].
    vmovsd  (%rcx,%rsi,8), %xmm4
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rsi,8)

    incq    %rsi
    cmpq    %r10, %rsi
    jb      .Lrow_scalar_loop

.Lrow_finish:
    # Reduce the four partial sums, then add the scalar-tail sum.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)

    # Advance to the next row.
    leaq    (%rdx,%r10,8), %rdx      # A += m
    addq    $8, %r8                  # ++q
    addq    $8, %rdi                 # ++r
    decq    %r11
    jne     .Lrow_loop

    vzeroupper
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
