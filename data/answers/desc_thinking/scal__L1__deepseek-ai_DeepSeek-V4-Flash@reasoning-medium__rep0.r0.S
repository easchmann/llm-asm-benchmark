/* scal: x[i] = a * x[i] for i in [0, n) */
    .text
    .globl  scal
    .type   scal, @function
scal:
    /* rdi = n, xmm0 = a, rsi = x */
    vbroadcastsd %xmm0, %ymm1   /* ymm1 = a repeated 8 times */

    movq    %rdi, %rcx          /* rcx = n */
    testq   %rcx, %rcx
    jle     .Lend               /* if (n <= 0) return */

.Lloop8:                        /* vectorized loop, 8 doubles at a time */
    cmpq    $8, %rcx
    jl      .Lless8
    vmovupd (%rsi), %ymm2       /* load 8 doubles */
    vmulpd  %ymm1, %ymm2, %ymm2 /* multiply by a */
    vmovupd %ymm2, (%rsi)       /* store back */
    addq    $64, %rsi           /* advance 8 doubles */
    subq    $8, %rcx
    jmp     .Lloop8

.Lless8:                        /* handle remaining 0..7 doubles */
    testq   %rcx, %rcx
    jz      .Lend
.Lscalar:
    movsd   (%rsi), %xmm2
    mulsd   %xmm0, %xmm2        /* xmm0 still holds a */
    movsd   %xmm2, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar

.Lend:
    vzeroupper                  /* clean up AVX state */
    ret
    .size   scal, .-scal
