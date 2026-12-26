    .text
    .globl mvt
    .type mvt, @function
mvt:
    # rax = number of columns handled by the vector loop
    movq    %rdi, %rax
    andq    $-4, %rax

    xorl    %r10d, %r10d                # i = 0

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2         # four-lane dot-product accumulator
    vbroadcastsd (%r8,%r10,8), %ymm3    # y_2[i] in every lane
    xorl    %r11d, %r11d                # j = 0

.Lvector_loop:
    cmpq    %rax, %r11
    jge     .Lreduce

    vmovupd (%r9,%r11,8), %ymm0         # A[i][j..j+3]
    vmovupd (%rcx,%r11,8), %ymm1        # y_1[j..j+3]

    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2

    vmulpd  %ymm3, %ymm0, %ymm4         # A[i][j..j+3] * y_2[i]
    vmovupd (%rdx,%r11,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)

    addq    $4, %r11
    jmp     .Lvector_loop

.Lreduce:
    # xmm0 = sum of the four lanes of ymm2
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lstore_x1

    vmovsd  (%r9,%r11,8), %xmm4         # A[i][j]

    vmulsd  (%rcx,%r11,8), %xmm4, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rdx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11,8)

    incq    %r11
    jmp     .Lscalar_loop

.Lstore_x1:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    leaq    (%r9,%rdi,8), %r9           # advance A by one row
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow_loop

    vzeroupper
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
