/* trmv: y = L * x, where L is an n x n lower-triangular matrix (row-major).
   System V: rdi = n, rsi = L, rdx = x, rcx = y.
   Only caller-saved registers are used; no stack frame. */

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    xorl    %r8d, %r8d              /* i = 0 (n >= 1, so enter row loop directly) */
.Lrow:
    leaq    1(%r8), %r10            /* r10 = i + 1 = number of used entries in row i */
    movq    %r10, %r11
    andq    $-4, %r11               /* r11 = (i+1) & ~3: vector-part length (<= i+1) */
    vxorpd  %ymm0, %ymm0, %ymm0     /* 4-lane accumulator */
    xorl    %r9d, %r9d              /* j = 0 */
    testq   %r11, %r11
    je      .Lreduce                /* vector part empty when i+1 < 4 */
.Lvec:
    vmovupd (%rsi,%r9,8), %ymm1     /* L[i][j..j+3] */
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    cmpq    %r11, %r9
    jb      .Lvec
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   /* fold 4 lanes into one scalar */
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0[0] = lane sum */
.Lscalar:
    cmpq    %r10, %r9               /* remaining columns j = r11 .. i */
    jae     .Lstore
    vmovsd  (%rsi,%r9,8), %xmm1
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lscalar
.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)     /* y[i] = sum */
    leaq    (%rsi,%rdi,8), %rsi     /* advance L row pointer by 8*n bytes */
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow
    vzeroupper
    ret
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
