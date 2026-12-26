    .text
    .globl bicg
    .type bicg, @function
bicg:
    # r is the seventh argument, passed on the stack.
    movq    8(%rsp), %r10

    # r11 = m rounded down to a multiple of four.
    movq    %rdi, %r11
    andq    $-4, %r11

    # Clear s, which has undefined initial contents.
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0

.Lclear_s_vector:
    cmpq    %r11, %rax
    jae     .Lclear_s_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_s_vector

.Lclear_s_scalar:
    cmpq    %rdi, %rax
    jae     .Lrow_loop
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_s_scalar

    .p2align 4
.Lrow_loop:
    # ymm2 accumulates A[i,:] * p; ymm3 contains r[i] in every lane.
    vxorpd  %ymm2, %ymm2, %ymm2
    vbroadcastsd (%r10), %ymm3
    xorl    %eax, %eax

.Lrow_vector:
    cmpq    %r11, %rax
    jae     .Lreduce_dot

    vmovupd (%rdx,%rax,8), %ymm4       # Four elements of A[i,:].

    # Accumulate four lanes of the dot product with p.
    vmulpd  (%r9,%rax,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # s[j:j+4] += A[i,j:j+4] * r[i].
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  (%rcx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lrow_vector

.Lreduce_dot:
    # Reduce the four double-precision lanes of ymm2 to a scalar in xmm2.
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2

.Lrow_scalar:
    cmpq    %rdi, %rax
    jae     .Lstore_q

    vmovsd  (%rdx,%rax,8), %xmm4       # A[i,j].

    # Dot-product tail.
    vmulsd  (%r9,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # s[j] += A[i,j] * r[i].
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  (%rcx,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lrow_scalar

.Lstore_q:
    vmovsd  %xmm2, (%r8)

    # Advance to the next matrix row and corresponding vector elements.
    leaq    (%rdx,%rdi,8), %rdx
    addq    $8, %r10
    addq    $8, %r8
    decq    %rsi
    jnz     .Lrow_loop

    vzeroupper
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
