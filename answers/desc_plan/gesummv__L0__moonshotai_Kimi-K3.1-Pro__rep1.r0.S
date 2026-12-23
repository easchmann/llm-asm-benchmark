    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # RAX = largest multiple of four not exceeding n.
    movq    %rdi, %rax
    andq    $-4, %rax

    xorl    %r10d, %r10d              # i = 0

.Louter_loop:
    vxorpd  %ymm2, %ymm2, %ymm2       # A*x partial sums
    vxorpd  %ymm3, %ymm3, %ymm3       # B*x partial sums
    xorl    %r11d, %r11d              # j = 0

.Lvector_loop:
    cmpq    %rax, %r11
    jae     .Lreduce

    vmovupd (%r8,%r11,8), %ymm4       # x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5      # A[i,j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdx,%r11,8), %ymm6      # B[i,j..j+3]
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    addq    $4, %r11
    jmp     .Lvector_loop

.Lreduce:
    # Reduce YMM2 to one scalar sum in the low lane of XMM2.
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Reduce YMM3 to one scalar sum in the low lane of XMM3.
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

.Lscalar_tail:
    cmpq    %rdi, %r11
    jae     .Lrow_finish

    vmovsd  (%r8,%r11,8), %xmm4       # x[j]

    vmovsd  (%rsi,%r11,8), %xmm5      # A[i,j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%rdx,%r11,8), %xmm6      # B[i,j]
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3

    incq    %r11
    jmp     .Lscalar_tail

.Lrow_finish:
    vmovsd  %xmm2, (%rcx)             # tmp[i] = completed A*x sum

    vmulsd  %xmm0, %xmm2, %xmm4       # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm5       # beta * B*x sum
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)

    # Advance to the next matrix row and output element.
    leaq    (%rsi,%rdi,8), %rsi
    leaq    (%rdx,%rdi,8), %rdx
    addq    $8, %rcx
    addq    $8, %r9

    incq    %r10
    cmpq    %rdi, %r10
    jb      .Louter_loop

    vzeroupper
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
