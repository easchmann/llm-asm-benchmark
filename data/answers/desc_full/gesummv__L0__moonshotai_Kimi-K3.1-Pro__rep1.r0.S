    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # Arguments:
    #   rdi = n, xmm0 = alpha, xmm1 = beta
    #   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    movq    %rdi, %r11
    andq    $-4, %r11              # Vectorized portion of each row
    xorl    %r10d, %r10d           # i = 0

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2    # Four partial sums for tmp[i]
    vxorpd  %ymm3, %ymm3, %ymm3    # Four partial sums for y[i]
    xorl    %eax, %eax             # j = 0

    cmpq    %r11, %rax
    jae     .Lreduce

.Lvector_loop:
    vmovupd (%r8, %rax, 8), %ymm4
    vmovupd (%rsi, %rax, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdx, %rax, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lvector_loop

.Lreduce:
    # Reduce the four tmp partial sums to xmm2[0].
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Reduce the four y partial sums to xmm3[0].
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    cmpq    %rdi, %rax
    jae     .Lrow_finish

.Lscalar_tail:
    vmovsd  (%r8, %rax, 8), %xmm4

    vmovsd  (%rsi, %rax, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%rdx, %rax, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar_tail

.Lrow_finish:
    vmovsd  %xmm2, (%rcx)          # tmp[i]

    vmulsd  %xmm2, %xmm0, %xmm4    # alpha * tmp[i]
    vmulsd  %xmm3, %xmm1, %xmm5    # beta * accumulated y[i]
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)

    leaq    (%rsi, %rdi, 8), %rsi  # Advance to the next matrix rows
    leaq    (%rdx, %rdi, 8), %rdx
    addq    $8, %rcx
    addq    $8, %r9

    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret
    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
