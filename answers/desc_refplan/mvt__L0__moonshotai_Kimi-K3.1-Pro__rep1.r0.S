    .text
    .globl mvt
    .type mvt, @function
mvt:
    # rax = n rounded down to a multiple of four
    movq    %rdi, %rax
    andq    $-4, %rax

    # r10 = i; r9 initially points to row zero of A
    xorl    %r10d, %r10d

.Lrow_loop:
    # Accumulate A[i][:] * y_1[:] in four vector lanes.
    vxorpd  %ymm2, %ymm2, %ymm2
    vbroadcastsd (%r8,%r10,8), %ymm3

    xorl    %r11d, %r11d

.Lvector_loop:
    cmpq    %rax, %r11
    jge     .Lreduce_sum

    # Load four consecutive elements of the current row.
    vmovupd (%r9,%r11,8), %ymm4

    # Dot-product contribution for x1[i].
    vmovupd (%rcx,%r11,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # A[i][j] * y_2[i] contributes to x2[j].
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%rdx,%r11,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)

    addq    $4, %r11
    jmp     .Lvector_loop

.Lreduce_sum:
    # Reduce [lane0,lane1,lane2,lane3] to a scalar in xmm2.
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lstore_x1

    vmovsd  (%r9,%r11,8), %xmm4

    # Add the tail contribution to the x1 dot product.
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # Add the corresponding tail contribution to x2[j].
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rdx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11,8)

    incq    %r11
    jmp     .Lscalar_loop

.Lstore_x1:
    vaddsd  (%rsi,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%r10,8)

    # Advance to the next row of A.
    leaq    (%r9,%rdi,8), %r9
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow_loop

    vzeroupper
    ret
    .size mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
