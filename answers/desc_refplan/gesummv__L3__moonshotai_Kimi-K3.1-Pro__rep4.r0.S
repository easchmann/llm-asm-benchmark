    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rax = n rounded down to a multiple of four.
    movq    %rdi, %rax
    andq    $-4, %rax

    # r10 = row index i.
    xorl    %r10d, %r10d

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    # ymm2 accumulates A*x, and ymm3 accumulates B*x.
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # r11 = column index j.
    xorl    %r11d, %r11d

.Lvector_loop:
    cmpq    %rax, %r11
    jge     .Lreduce

    vmovupd (%r8,%r11,8), %ymm4
    vmovupd (%rsi,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    jmp     .Lvector_loop

.Lreduce:
    # Reduce the four lanes of the A accumulator.
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Reduce the four lanes of the B accumulator.
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lstore

    vmovsd  (%r8,%r11,8), %xmm4

    vmovsd  (%rsi,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%rdx,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %r11
    jmp     .Lscalar_loop

.Lstore:
    # tmp[i] is an unchecked intermediate containing the unscaled A sum.
    vmovsd  %xmm2, (%rcx,%r10,8)

    # y[i] = alpha * A_sum + beta * B_sum.
    vmulsd  %xmm2, %xmm0, %xmm4
    vmulsd  %xmm3, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)

    # Advance to the next pair of matrix rows.
    leaq    (%rsi,%rdi,8), %rsi
    leaq    (%rdx,%rdi,8), %rdx

    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
