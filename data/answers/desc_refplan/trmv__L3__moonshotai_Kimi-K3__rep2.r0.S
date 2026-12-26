/* trmv: y = L * x, L lower-triangular n x n (row-major), x,y length n. */

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    /* rdi = n, rsi = L (current row pointer), rdx = x, rcx = y */
    xorl    %r8d, %r8d              /* i = 0 */
.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone

    leaq    1(%r8), %r10            /* r10 = i + 1 = used entries in row */
    movq    %r10, %r11
    andq    $-4, %r11               /* r11 = multiple of 4 <= i + 1 */

    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator */
    xorl    %r9d, %r9d              /* j = 0 */

/* vector part: j = 0, 4, 8, ... while j < r11 (never touches j > i) */
.Lvec:
    cmpq    %r11, %r9
    jge     .Lreduce
    vmovupd (%rsi,%r9,8), %ymm1     /* L[i][j..j+3] */
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lvec

/* horizontal sum of the 4 lanes into scalar xmm0 */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     /* 2 lanes in xmm0 */
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     /* scalar sum in xmm0 */

/* scalar part: j = r11 .. i */
.Lscalar:
    cmpq    %r10, %r9
    jge     .Lstore
    vmovsd  (%rsi,%r9,8), %xmm1
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lscalar

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)     /* y[i] = sum */
    leaq    (%rsi,%rdi,8), %rsi     /* advance row pointer by 8*n */
    incq    %r8
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
