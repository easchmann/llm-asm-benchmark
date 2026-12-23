/* scal: void scal(long n, double a, double *x) */
/* x[i] = a * x[i] for i = 0 .. n-1 */

    .text
    .globl  scal
    .type   scal, @function

scal:
    /* System V AMD64: rdi = n, xmm0 = a, rsi = x */

    /* Broadcast a to all four doubles of ymm1 */
    vbroadcastsd %xmm0, %ymm1

    /* Compute vector count = n / 4 and remainder = n % 4 */
    movq    %rdi, %rcx          /* rcx = n */
    movq    %rcx, %rdx
    andq    $3, %rdx            /* rdx = n & 3 (remainder) */
    shrq    $2, %rcx            /* rcx = n >> 2 (vector count) */

    /* If no full vectors, jump to scalar remainder */
    testq   %rcx, %rcx
    jz      .Lscalar_remainder

    /* Process 4 doubles (one 256-bit vector) per iteration */
.Lvector_loop:
    vmovupd (%rsi), %ymm0       /* load 4 doubles */
    vmulpd  %ymm1, %ymm0, %ymm0 /* multiply by a (broadcast) */
    vmovupd %ymm0, (%rsi)       /* store back */
    addq    $32, %rsi           /* advance pointer by 32 bytes */
    decq    %rcx
    jnz     .Lvector_loop

.Lscalar_remainder:
    /* Process leftover elements (0..3) one at a time */
    testq   %rdx, %rdx
    jz      .Ldone
    movq    %rdx, %rcx
.Lscalar_loop:
    vmovsd  (%rsi), %xmm0       /* load one double */
    vmulsd  %xmm1, %xmm0, %xmm0 /* multiply by a (low 64 bits of xmm1) */
    vmovsd  %xmm0, (%rsi)       /* store back */
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    ret

    .size   scal, .-scal
