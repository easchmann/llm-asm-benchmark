/* trmv: y = L * x for lower-triangular L, row-major */
    .text
    .globl  trmv
    .type   trmv, @function

trmv:
    /* System V: rdi=n, rsi=L, rdx=x, rcx=y */
    vzeroupper

    /* r8 = i = 0 */
    xorl    %r8d, %r8d

.Lrow_loop:
    /* if (i >= n) done */
    cmpq    %rdi, %r8
    jge     .Ldone

    /* r10 = i + 1 (number of columns used) */
    leaq    1(%r8), %r10

    /* r11 = (i+1) & -4, number of vector iterations (4 per iter) */
    movq    %r10, %r11
    andq    $-4, %r11

    /* ymm0 = 0.0 */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* r9 = j = 0 */
    xorl    %r9d, %r9d

    /* Vector loop: j < r11, step 4 */
    cmpq    %r11, %r9
    jge     .Lscalar

.Lvec_loop:
    /* load 4 L values: L[i][j..j+3] at rsi + 8*j */
    vmovupd (%rsi,%r9,8), %ymm1
    /* multiply by x[j..j+3] */
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    /* add to sum */
    vaddpd  %ymm1, %ymm0, %ymm0

    /* j += 4 */
    addq    $4, %r9
    cmpq    %r11, %r9
    jl      .Lvec_loop

.Lscalar:
    /* horizontal reduce ymm0 to scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* scalar tail: j from r11 to i (inclusive) */
    cmpq    %r10, %r11  /* r11 == i+1? */
    jge     .Lstore

.Lscalar_loop:
    /* load L[i][j] and x[j] */
    movsd   (%rsi,%r9,8), %xmm1
    mulsd   (%rdx,%r9,8), %xmm1
    addsd   %xmm1, %xmm0

    /* j++ */
    incq    %r9
    cmpq    %r10, %r9
    jl      .Lscalar_loop

.Lstore:
    /* y[i] = sum */
    movsd   %xmm0, (%rcx,%r8,8)

    /* advance row pointer: L += n */
    leaq    (%rsi,%rdi,8), %rsi

    /* i++ */
    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   trmv, .-trmv
