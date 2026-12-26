    .text
    .globl  bicg
    .type   bicg, @function

bicg:
    # The seventh argument, r, is passed on the stack.
    movq    8(%rsp), %r11

    # Zero s[0..m-1].
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax                # j
    movq    %rdi, %r10
    andq    $-4, %r10                 # largest multiple of 4 <= m

.Lzero_s_vector_test:
    cmpq    %r10, %rax
    jge     .Lzero_s_scalar_test
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_s_vector_test

.Lzero_s_scalar_test:
    cmpq    %rdi, %rax
    jge     .Lzero_s_done
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_s_scalar_test

.Lzero_s_done:
    testq   %rsi, %rsi
    jle     .Lreturn

    # rdx points to the current row of A, r11 to r[i], and r8 to q[i].
.Lrow:
    vbroadcastsd (%r11), %ymm1         # r[i] in all four lanes
    vxorpd  %ymm2, %ymm2, %ymm2       # vector accumulator for q[i]
    xorl    %eax, %eax                # j = 0

    movq    %rdi, %r10
    andq    $-4, %r10                 # vectorized portion of this row

.Linner_vector_test:
    cmpq    %r10, %rax
    jge     .Lreduce_q

    # Load four A elements and update the corresponding four s elements.
    vmovupd (%rdx,%rax,8), %ymm3       # A[i,j..j+3]
    vmovupd (%rcx,%rax,8), %ymm4       # s[j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm5        # r[i] * A
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)

    # Accumulate four contributions to q[i].
    vmovupd (%r9,%rax,8), %ymm5        # p[j..j+3]
    vmulpd  %ymm3, %ymm5, %ymm5        # A * p
    vaddpd  %ymm5, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .Linner_vector_test

.Lreduce_q:
    # Reduce the four vector lanes to the low scalar lane of xmm2.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Linner_scalar_test:
    cmpq    %rdi, %rax
    jge     .Lstore_q

    vmovsd  (%rdx,%rax,8), %xmm3       # A[i,j]
    vmulsd  %xmm1, %xmm3, %xmm4        # r[i] * A[i,j]
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)

    vmulsd  (%r9,%rax,8), %xmm3, %xmm3 # A[i,j] * p[j]
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    jmp     .Linner_scalar_test

.Lstore_q:
    vmovsd  %xmm2, (%r8)

    leaq    (%rdx,%rdi,8), %rdx        # next row of A
    addq    $8, %r11                   # next r[i]
    addq    $8, %r8                    # next q[i]
    decq    %rsi
    jnz     .Lrow

.Lreturn:
    vzeroupper
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
