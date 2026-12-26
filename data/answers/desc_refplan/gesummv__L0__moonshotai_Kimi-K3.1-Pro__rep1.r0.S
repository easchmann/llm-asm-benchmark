    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    # rdi = n, rsi = A row, rdx = B row
    # rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n rounded down to a multiple of 4
    xorl    %r10d, %r10d            # i = 0

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     # four partial sums for A
    vxorpd  %ymm3, %ymm3, %ymm3     # four partial sums for B
    xorl    %r11d, %r11d            # j = 0

.Lvector_test:
    cmpq    %rax, %r11
    jge     .Lreduce

    vmovupd (%r8,%r11,8), %ymm4     # x[j..j+3]

    vmovupd (%rsi,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    jmp     .Lvector_test

.Lreduce:
    # Reduce the A accumulator to a scalar in the low lane of xmm2.
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Reduce the B accumulator to a scalar in the low lane of xmm3.
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

.Lscalar_test:
    cmpq    %rdi, %r11
    jge     .Lfinish_row

    vmovsd  (%r8,%r11,8), %xmm4

    vmovsd  (%rsi,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%rdx,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %r11
    jmp     .Lscalar_test

.Lfinish_row:
    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i] = A-row dot x

    vmulsd  %xmm2, %xmm0, %xmm2     # alpha * tmp[i]
    vmulsd  %xmm3, %xmm1, %xmm3     # beta * B-row dot x
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)

    leaq    (%rsi,%rdi,8), %rsi     # advance A by one row
    leaq    (%rdx,%rdi,8), %rdx     # advance B by one row
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow_loop

    vzeroupper
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
