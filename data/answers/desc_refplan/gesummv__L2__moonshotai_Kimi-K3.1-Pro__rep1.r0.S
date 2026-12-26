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
    vxorpd  %ymm2, %ymm2, %ymm2       # Accumulator for A*x.
    vxorpd  %ymm3, %ymm3, %ymm3       # Accumulator for B*x.
    xorl    %r11d, %r11d              # r11 = column index j.

    cmpq    %r11, %rax
    jle     .Lreduce

.Lvector_loop:
    vmovupd (%r8,%r11,8), %ymm4       # x[j..j+3]

    vmovupd (%rsi,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    cmpq    %r11, %rax
    jg      .Lvector_loop

.Lreduce:
    # Reduce the four lanes of the A accumulator to one scalar.
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Reduce the four lanes of the B accumulator to one scalar.
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

.Lscalar_loop:
    cmpq    %r11, %rdi
    jle     .Lrow_store

    vmovsd  (%r8,%r11,8), %xmm4

    vmovsd  (%rsi,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%rdx,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %r11
    jmp     .Lscalar_loop

.Lrow_store:
    vmovsd  %xmm2, (%rcx,%r10,8)      # tmp[i] = (A*x)[i]

    vmulsd  %xmm0, %xmm2, %xmm4       # alpha * A-sum
    vmulsd  %xmm1, %xmm3, %xmm5       # beta * B-sum
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)       # y[i]

    # Advance both matrix pointers to the next row (8*n bytes).
    leaq    (%rsi,%rdi,8), %rsi
    leaq    (%rdx,%rdi,8), %rdx

    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow_loop

    vzeroupper
    ret
    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
