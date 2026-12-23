    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    # Load the seventh argument, r, from the stack.
    movq    8(%rsp), %r10

    # r11 is the largest multiple of four not exceeding m.
    movq    %rdi, %r11
    andq    $-4, %r11

    # Clear s[0..m-1].
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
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

    # Each iteration processes one row of A.
.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2       # q[i] accumulator
    vbroadcastsd (%r10), %ymm3        # r[i] in all four lanes
    xorl    %eax, %eax                # j = 0

.Lrow_vector:
    cmpq    %r11, %rax
    jge     .Lreduce_q

    vmovupd (%rdx,%rax,8), %ymm4      # A[i][j..j+3]

    # Accumulate A[i][j] * p[j] into the four q accumulators.
    vmulpd  (%r9,%rax,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # s[j] += r[i] * A[i][j].
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lrow_vector

.Lreduce_q:
    # Reduce the four q accumulators to a scalar in xmm2.
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

.Lrow_scalar:
    cmpq    %rdi, %rax
    jge     .Lstore_q

    vmovsd  (%rdx,%rax,8), %xmm4      # A[i][j]

    # q[i] += A[i][j] * p[j].
    vmulsd  (%r9,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # s[j] += r[i] * A[i][j].
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lrow_scalar

.Lstore_q:
    vmovsd  %xmm2, (%r8)

    # Advance to the next row and its corresponding r and q elements.
    leaq    (%rdx,%rdi,8), %rdx
    addq    $8, %r10
    addq    $8, %r8
    decq    %rsi
    jnz     .Lrow_loop

    vzeroupper
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
