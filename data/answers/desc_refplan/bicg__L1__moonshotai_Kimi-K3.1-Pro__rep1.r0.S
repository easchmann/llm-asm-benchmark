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
.Lclear_vector:
    cmpq    %r11, %rax
    jge     .Lclear_tail
    vmovups %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_vector

.Lclear_tail:
    cmpq    %rdi, %rax
    jge     .Lrow_loop
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_tail

.Lrow_loop:
    # ymm2 accumulates the row's dot product; ymm3 holds r[i].
    vxorpd      %ymm2, %ymm2, %ymm2
    vbroadcastsd (%r10), %ymm3
    xorl        %eax, %eax

.Lrow_vector:
    cmpq    %r11, %rax
    jge     .Lreduce_dot

    # ymm4 = A[i][j..j+3].
    vmovups (%rdx,%rax,8), %ymm4

    # Accumulate A[i][j] * p[j] into the four dot-product lanes.
    vmovups (%r9,%rax,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # s[j..j+3] += A[i][j..j+3] * r[i].
    vmovups (%rcx,%rax,8), %ymm5
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovups %ymm5, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lrow_vector

.Lreduce_dot:
    # Add the upper and lower 128-bit halves, then the two doubles.
    vextractf128 $1, %ymm2, %xmm1
    vaddpd       %xmm1, %xmm2, %xmm2
    vunpckhpd    %xmm2, %xmm2, %xmm1
    vaddsd       %xmm1, %xmm2, %xmm2

.Lrow_tail:
    cmpq    %rdi, %rax
    jge     .Lstore_q

    # Scalar dot-product tail.
    vmovsd  (%rdx,%rax,8), %xmm4
    vmulsd  (%r9,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # Scalar s tail; xmm3 still contains r[i].
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%rcx,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lrow_tail

.Lstore_q:
    vmovsd  %xmm2, (%r8)

    # Advance to the next row.
    leaq    (%rdx,%rdi,8), %rdx
    addq    $8, %r10
    addq    $8, %r8
    decq    %rsi
    jnz     .Lrow_loop

    vzeroupper
    ret
    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
