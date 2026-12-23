    .text
    .globl mvt
    .type mvt, @function
mvt:
    # rdi = n, rsi = x1, rdx = x2
    # rcx = y_1, r8 = y_2, r9 = current row of A

    movq    %rdi, %rax
    andq    $-4, %rax              # rax = n rounded down to a multiple of 4
    xorl    %r10d, %r10d           # i = 0

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2    # four-lane dot-product accumulator
    vbroadcastsd (%r8,%r10,8), %ymm3
    xorl    %r11d, %r11d           # j = 0

    cmpq    %rax, %r11
    jae     .Lreduce

.Lvector_loop:
    vmovupd (%r9,%r11,8), %ymm4    # A[i][j..j+3]
    vmovupd (%rcx,%r11,8), %ymm5   # y_1[j..j+3]

    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # x2[j..j+3] += A[i][j..j+3] * y_2[i]
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rdx,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)

    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lvector_loop

.Lreduce:
    # Reduce ymm2 to one scalar in the low element of xmm2.
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    cmpq    %rdi, %r11
    jae     .Lstore_x1

.Lscalar_loop:
    vmovsd  (%r9,%r11,8), %xmm4    # A[i][j]

    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # x2[j] += A[i][j] * y_2[i]
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rdx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11,8)

    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lscalar_loop

.Lstore_x1:
    vaddsd  (%rsi,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%r10,8)

    leaq    (%r9,%rdi,8), %r9      # advance A by one row: 8*n bytes
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret
    .size mvt, .-mvt
