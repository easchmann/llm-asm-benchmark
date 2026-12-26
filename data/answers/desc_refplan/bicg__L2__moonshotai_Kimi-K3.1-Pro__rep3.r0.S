    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Load the seventh argument, r, from the stack.
    movq    8(%rsp), %r10

    # r11 = number of columns handled by the four-wide vector loop.
    movq    %rdi, %r11
    andq    $-4, %r11

    # Clear s, whose initial contents are undefined.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Lclear_s_vector:
    cmpq    %r11, %rax
    jge     .Lclear_s_scalar
    vmovups %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_s_vector

.Lclear_s_scalar:
    cmpq    %rdi, %rax
    jge     .Lrow_loop
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_s_scalar

    # Each iteration handles one row of A.
    # rdx = current row, r10 = &r[i], r8 = &q[i], rsi = rows remaining.
.Lrow_loop:
    vxorpd      %ymm2, %ymm2, %ymm2
    vbroadcastsd (%r10), %ymm3
    xorl        %eax, %eax

.Lrow_vector:
    cmpq    %r11, %rax
    jge     .Lreduce_sum

    # Accumulate four products for q[i] = A[i,:] * p.
    vmovups (%rdx,%rax,8), %ymm4
    vmovups (%r9,%rax,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # Accumulate s[j] += A[i,j] * r[i] for four columns.
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovups (%rcx,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovups %ymm5, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lrow_vector

.Lreduce_sum:
    # Reduce the four lanes of ymm2 to a scalar in xmm2.
    vextractf128 $1, %ymm2, %xmm4
    vaddpd       %xmm4, %xmm2, %xmm2
    vpermilpd    $1, %xmm2, %xmm4
    vaddsd       %xmm4, %xmm2, %xmm2

.Lrow_scalar:
    cmpq    %rdi, %rax
    jge     .Lrow_done

    vmovsd  (%rdx,%rax,8), %xmm4

    # q[i] += A[i,j] * p[j].
    vmulsd  (%r9,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # s[j] += A[i,j] * r[i].
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lrow_scalar

.Lrow_done:
    vmovsd  %xmm2, (%r8)

    # Advance to the next matrix row and vector elements.
    leaq    (%rdx,%rdi,8), %rdx
    addq    $8, %r10
    addq    $8, %r8
    decq    %rsi
    jne     .Lrow_loop

    vzeroupper
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
