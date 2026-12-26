    .text
    .globl mvt
    .type mvt, @function
mvt:
    # rax = n rounded down to a multiple of four.
    movq    %rdi, %rax
    andq    $-4, %rax

    # r10 = row index i; r9 already points to row zero of A.
    xorl    %r10d, %r10d

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2
    vbroadcastsd (%r8,%r10,8), %ymm3

    xorl    %r11d, %r11d
    testq   %rax, %rax
    jz      .Lreduce

.Lvector_loop:
    # ymm4 = A[i][j..j+3]
    vmovupd (%r9,%r11,8), %ymm4

    # Accumulate A[i][j..j+3] * y_1[j..j+3].
    vmovupd (%rcx,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # x2[j..j+3] += A[i][j..j+3] * y_2[i].
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%rdx,%r11,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%r11,8)

    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lvector_loop

.Lreduce:
    # Reduce the four dot-product lanes into the low scalar of xmm2.
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Handle the remaining zero to three columns.
    cmpq    %rdi, %r11
    jae     .Lupdate_x1

.Lscalar_loop:
    vmovsd  (%r9,%r11,8), %xmm4

    # Add A[i][j] * y_1[j] to the row dot product.
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # x2[j] += A[i][j] * y_2[i].
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rdx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11,8)

    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lscalar_loop

.Lupdate_x1:
    vaddsd  (%rsi,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%r10,8)

    # Advance to the next row of A.
    leaq    (%r9,%rdi,8), %r9
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret
    .size mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
