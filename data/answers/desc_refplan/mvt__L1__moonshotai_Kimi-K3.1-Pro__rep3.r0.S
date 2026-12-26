    .text
    .globl mvt
    .type mvt, @function
mvt:
    # rax = n rounded down to a multiple of four
    movq    %rdi, %rax
    andq    $-4, %rax

    # r10 = row index i; r9 initially points to row zero of A
    xorl    %r10d, %r10d
    testq   %rdi, %rdi
    jle     .Ldone

.Lrow_loop:
    # Accumulator for the row dot product and broadcast y_2[i].
    vxorpd  %ymm2, %ymm2, %ymm2
    vbroadcastsd (%r8,%r10,8), %ymm3

    xorl    %r11d, %r11d

.Lvector_loop:
    cmpq    %rax, %r11
    jae     .Lreduce

    # Load four consecutive elements of the current row.
    vmovupd (%r9,%r11,8), %ymm4

    # ymm2 += A[i][j..j+3] * y_1[j..j+3]
    vmovupd (%rcx,%r11,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # x2[j..j+3] += A[i][j..j+3] * y_2[i]
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%rdx,%r11,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)

    addq    $4, %r11
    jmp     .Lvector_loop

.Lreduce:
    # Reduce the four double-precision lanes of ymm2 to xmm2[63:0].
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

.Lscalar_loop:
    cmpq    %rdi, %r11
    jae     .Lrow_finish

    # xmm2 += A[i][j] * y_1[j]
    vmovsd  (%r9,%r11,8), %xmm4
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # x2[j] += A[i][j] * y_2[i]
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%rdx,%r11,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%r11,8)

    incq    %r11
    jmp     .Lscalar_loop

.Lrow_finish:
    # Add this row's dot product to the initial value of x1[i].
    vaddsd  (%rsi,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%r10,8)

    # Advance A by one row: 8*n bytes.
    leaq    (%r9,%rdi,8), %r9
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
