    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Load the seventh argument, r, from the stack.
    movq    8(%rsp), %r10

    # r11 = m rounded down to a multiple of four.
    movq    %rdi, %r11
    andq    $-4, %r11

    # Clear s[0..m-1].
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lclear_s_vector:
    cmpq    %r11, %rax
    jae     .Lclear_s_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_s_vector

.Lclear_s_scalar:
    cmpq    %rdi, %rax
    jae     .Lclear_s_done
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_s_scalar

.Lclear_s_done:
    testq   %rsi, %rsi
    jle     .Ldone

.Lrow_loop:
    # ymm2 accumulates q[i]; ymm3 contains r[i] in every lane.
    vxorpd      %ymm2, %ymm2, %ymm2
    vbroadcastsd (%r10), %ymm3
    xorl        %eax, %eax

.Lrow_vector:
    cmpq    %r11, %rax
    jae     .Lreduce_q

    # ymm4 = A[i][j..j+3]
    vmovupd (%rdx,%rax,8), %ymm4

    # Accumulate the dot product with p.
    vmovupd (%r9,%rax,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # s[j..j+3] += A[i][j..j+3] * r[i]
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%rcx,%rax,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lrow_vector

.Lreduce_q:
    # Reduce four double lanes to one scalar in xmm2.
    vextractf128 $1, %ymm2, %xmm4
    vaddpd       %xmm4, %xmm2, %xmm2
    vunpckhpd    %xmm2, %xmm2, %xmm4
    vaddsd       %xmm4, %xmm2, %xmm2

.Lrow_scalar:
    cmpq    %rdi, %rax
    jae     .Lstore_q

    vmovsd  (%rdx,%rax,8), %xmm4

    # q[i] += A[i][j] * p[j]
    vmulsd  (%r9,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # s[j] += A[i][j] * r[i]
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%rcx,%rax,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lrow_scalar

.Lstore_q:
    vmovsd  %xmm2, (%r8)

    # Advance to the next row and next elements of r and q.
    leaq    (%rdx,%rdi,8), %rdx
    addq    $8, %r10
    addq    $8, %r8
    decq    %rsi
    jnz     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
