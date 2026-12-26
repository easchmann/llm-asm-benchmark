/* dot function: compute dot product of two double arrays */
    .text
    .globl dot
dot:
    /* rdi = n (long), rsi = x (const double*), rdx = y (const double*) */
    vxorps %ymm0, %ymm0, %ymm0      /* vector accumulator = 0 */
    vxorps %xmm3, %xmm3, %xmm3      /* scalar accumulator = 0 */

    /* Main vector loop: process 4 doubles at a time */
    cmp $4, %rdi
    jl .Ltail
.Lloop:
    vmovupd (%rsi), %ymm1           /* load 4 x values */
    vmovupd (%rdx), %ymm2           /* load 4 y values */
    vmulpd %ymm2, %ymm1, %ymm1      /* multiply elementwise */
    vaddpd %ymm1, %ymm0, %ymm0      /* accumulate */
    add $32, %rsi
    add $32, %rdx
    sub $4, %rdi
    cmp $4, %rdi
    jge .Lloop

.Ltail:
    /* Handle remaining elements (0..3) with scalar code */
    test %rdi, %rdi
    jz .Ldone
.Lscalar:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm3
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lscalar

.Ldone:
    /* Reduce the 4 partial sums in ymm0 to a single scalar */
    vextractf128 $1, %ymm0, %xmm1   /* get upper 128 bits (sums 3,4) */
    vaddpd %xmm1, %xmm0, %xmm0      /* add low and high (now 2 partial sums) */
    vunpckhpd %xmm0, %xmm0, %xmm1   /* extract high sum */
    vaddsd %xmm1, %xmm0, %xmm0      /* add to low sum */
    vaddsd %xmm3, %xmm0, %xmm0      /* add scalar accumulator */
    vzeroupper                       /* avoid AVX-SSE transition penalty */
    ret
