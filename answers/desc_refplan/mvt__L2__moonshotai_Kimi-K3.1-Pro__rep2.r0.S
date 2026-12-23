    .text
    .globl mvt
    .type mvt, @function
mvt:
    # rax = number of columns handled by the vector loop
    movq    %rdi, %rax
    andq    $-4, %rax

    xorl    %r10d, %r10d              # i = 0

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2       # dot-product accumulator
    vbroadcastsd (%r8,%r10,8), %ymm3  # y_2[i] in all four lanes

    xorl    %r11d, %r11d              # j = 0

.Lvector_loop:
    cmpq    %rax, %r11
    jge     .Lreduce

    vmovupd (%r9,%r11,8), %ymm4       # A[i][j..j+3]
    vmovupd (%rcx,%r11,8), %ymm5      # y_1[j..j+3]

    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmulpd  %ymm3, %ymm4, %ymm4       # A[i][j..j+3] * y_2[i]
    vmovupd (%rdx,%r11,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)

    addq    $4, %r11
    jmp     .Lvector_loop

.Lreduce:
    # Sum the four lanes of ymm2 into the low scalar of xmm2.
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lstore_x1

    vmovsd  (%r9,%r11,8), %xmm4       # A[i][j]
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vmovsd  (%r9,%r11,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4       # A[i][j] * y_2[i]
    vaddsd  (%rdx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11,8)

    incq    %r11
    jmp     .Lscalar_loop

.Lstore_x1:
    vaddsd  (%rsi,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%r10,8)

    leaq    (%r9,%rdi,8), %r9         # advance A by one row (8*n bytes)
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
