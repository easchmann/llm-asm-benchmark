    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rax = n rounded down to a multiple of four
    movq    %rdi, %rax
    andq    $-4, %rax

    # r10 = row index i
    xorl    %r10d, %r10d

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2       # sum for A
    vxorpd  %ymm3, %ymm3, %ymm3       # sum for B
    xorl    %r11d, %r11d              # column index j

    testq   %rax, %rax
    je      .Lreduce

.Lvector_loop:
    vmovupd (%r8,%r11,8), %ymm4       # x[j..j+3]

    vmovupd (%rsi,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lvector_loop

.Lreduce:
    # Reduce the four lanes of the A accumulator to xmm2[0].
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Reduce the four lanes of the B accumulator to xmm3[0].
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

.Lscalar_test:
    cmpq    %rdi, %r11
    jae     .Lrow_done

    vmovsd  (%r8,%r11,8), %xmm4       # x[j]

    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmulsd  (%rdx,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    incq    %r11
    jmp     .Lscalar_test

.Lrow_done:
    vmovsd  %xmm2, (%rcx,%r10,8)      # tmp[i] = A-sum

    vmulsd  %xmm0, %xmm2, %xmm2       # alpha * A-sum
    vmulsd  %xmm1, %xmm3, %xmm3       # beta * B-sum
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)       # y[i]

    incq    %r10
    leaq    (%rsi,%rdi,8), %rsi       # advance A by one row
    leaq    (%rdx,%rdi,8), %rdx       # advance B by one row
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
