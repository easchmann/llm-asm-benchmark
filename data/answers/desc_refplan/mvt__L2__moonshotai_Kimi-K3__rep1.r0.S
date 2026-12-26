    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    /* rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A (row ptr) */
    /* rax = n & -4, r10 = i, r11 = j                          */
    movq    %rdi, %rax
    andq    $-4, %rax
    xorl    %r10d, %r10d
    cmpq    %rdi, %r10
    jge     .Ldone

.Lrow:
    /* dot-product accumulator for row i, and y_2[i] broadcast */
    vxorpd      %ymm2, %ymm2, %ymm2
    vbroadcastsd (%r8,%r10,8), %ymm3

    /* vector part: four columns at a time */
    xorl    %r11d, %r11d
    cmpq    %rax, %r11
    jge     .Lreduce
.Lvec:
    vmovupd (%r9,%r11,8), %ymm4       /* A[i][j..j+3]          */
    vmulpd  (%rcx,%r11,8), %ymm4, %ymm5   /* A * y_1           */
    vaddpd  %ymm5, %ymm2, %ymm2       /* accumulate dot        */
    vmulpd  %ymm3, %ymm4, %ymm4       /* A * y_2[i]            */
    vaddpd  (%rdx,%r11,8), %ymm4, %ymm4   /* add current x2    */
    vmovupd %ymm4, (%rdx,%r11,8)      /* store x2[j..j+3]      */
    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lvec

.Lreduce:
    /* reduce ymm2 (4 lanes) to one scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    /* scalar tail: remaining columns (also handles n < 4) */
.Lscalar:
    cmpq    %rdi, %r11
    jge     .Lstore
    vmovsd  (%r9,%r11,8), %xmm4       /* A[i][j]               */
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5   /* A * y_1[j]      */
    vaddsd  %xmm5, %xmm2, %xmm2       /* accumulate dot        */
    vmulsd  %xmm3, %xmm4, %xmm5       /* A * y_2[i] (low lane) */
    vaddsd  (%rdx,%r11,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%r11,8)      /* x2[j] += ...          */
    addq    $1, %r11
    jmp     .Lscalar

.Lstore:
    vaddsd  (%rsi,%r10,8), %xmm2, %xmm2   /* x1[i] += dot      */
    vmovsd  %xmm2, (%rsi,%r10,8)
    leaq    (%r9,%rdi,8), %r9             /* next row of A     */
    addq    $1, %r10
    cmpq    %rdi, %r10
    jl      .Lrow

.Ldone:
    vzeroupper
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
