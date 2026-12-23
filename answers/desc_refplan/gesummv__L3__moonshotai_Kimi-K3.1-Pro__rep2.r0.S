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
    vxorpd  %ymm2, %ymm2, %ymm2       # A-row accumulator
    vxorpd  %ymm3, %ymm3, %ymm3       # B-row accumulator
    xorl    %r11d, %r11d              # j = 0

    cmpq    %rax, %r11
    jae     .Lreduce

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
    # Reduce the four A-sum lanes to xmm2[0].
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Reduce the four B-sum lanes to xmm3[0].
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    # Handle the remaining zero to three columns.
    cmpq    %rdi, %r11
    jae     .Lstore_row

.Lscalar_loop:
    vmovsd  (%r8,%r11,8), %xmm4

    vmovsd  (%rsi,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%rdx,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lscalar_loop

.Lstore_row:
    vmovsd  %xmm2, (%rcx,%r10,8)      # tmp[i] = A-row sum

    vmulsd  %xmm0, %xmm2, %xmm2       # alpha * A-row sum
    vmulsd  %xmm1, %xmm3, %xmm3       # beta * B-row sum
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)

    # Advance both matrix pointers by one row (8*n bytes).
    leaq    (%rsi,%rdi,8), %rsi
    leaq    (%rdx,%rdi,8), %rdx

    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret
    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
