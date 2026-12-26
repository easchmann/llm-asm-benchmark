    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Load r, the seventh argument, from the stack.
    movq    8(%rsp), %r10

    # r11 = m rounded down to a multiple of four.
    movq    %rdi, %r11
    andq    $-4, %r11

    # Clear s[0..m-1].
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
.Lclear_vector:
    cmpq    %r11, %rax
    jge     .Lclear_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_vector

.Lclear_scalar:
    cmpq    %rdi, %rax
    jge     .Lrow_loop
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_scalar

    # Process one row of A per iteration.
    # rdx = current row, r10 = &r[i], r8 = &q[i], rsi = rows left.
.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2       # Dot-product accumulator.
    vbroadcastsd (%r10), %ymm3        # Broadcast r[i].
    xorl    %eax, %eax                # j = 0.

.Lrow_vector:
    cmpq    %r11, %rax
    jge     .Lreduce_dot

    vmovupd (%rdx,%rax,8), %ymm4      # A[i][j..j+3]
    vmovupd (%r9,%rax,8), %ymm5       # p[j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2       # Accumulate A * p.

    vmulpd  %ymm3, %ymm4, %ymm4       # A[i][j..j+3] * r[i]
    vmovupd (%rcx,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)      # Accumulate into s.

    addq    $4, %rax
    jmp     .Lrow_vector

.Lreduce_dot:
    # Reduce the four double lanes of ymm2 into the low lane of xmm2.
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2

.Lrow_scalar:
    cmpq    %rdi, %rax
    jge     .Lrow_done

    vmovsd  (%rdx,%rax,8), %xmm4      # A[i][j]
    vmulsd  (%r9,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2       # Dot product += A[i][j] * p[j].

    vmulsd  %xmm3, %xmm4, %xmm4       # A[i][j] * r[i]
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)      # s[j] += ...

    incq    %rax
    jmp     .Lrow_scalar

.Lrow_done:
    vmovsd  %xmm2, (%r8)              # q[i] = dot product.

    leaq    (%rdx,%rdi,8), %rdx       # Advance A by one row.
    addq    $8, %r10
    addq    $8, %r8
    decq    %rsi
    jnz     .Lrow_loop

    vzeroupper
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
