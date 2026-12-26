/* gesummv.S - AVX2 implementation of gesummv */
#include <sys/asm.h>

/* void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y) */
.section .text
.balign 16
.globl gesummv
.type gesummv,@function
gesummv:
    /* Arguments (System V AMD64):
     * rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
     * xmm0 = alpha, xmm1 = beta
     */

    mov     rax, rdi                /* rax = n */
    and     rax, -4                 /* rax = n & -4 (vector loop limit) */
    xor     r10, r10                /* r10 = row index i = 0 */

.Louter:
    vxorpd  ymm2, ymm2, ymm2        /* clear A accumulator */
    vxorpd  ymm3, ymm3, ymm3        /* clear B accumulator */
    xor     r11, r11                /* r11 = column index j = 0 */

    /* Vector loop: process 4 columns at a time */
.Lvec:
    cmp     r11, rax
    jge     .Lreduce                /* if j >= n& -4, exit vector loop */

    vmovupd ymm4, [r8 + r11*8]      /* load x[j..j+3] */
    vmovupd ymm5, [rsi + r11*8]     /* load A[i][j..j+3] */
    vmulpd  ymm5, ymm5, ymm4        /* A * x */
    vaddpd  ymm2, ymm2, ymm5        /* accumulate A */

    vmovupd ymm5, [rdx + r11*8]     /* load B[i][j..j+3] */
    vmulpd  ymm5, ymm5, ymm4        /* B * x (reuse x in ymm4) */
    vaddpd  ymm3, ymm3, ymm5        /* accumulate B */

    add     r11, 4                  /* j += 4 */
    jmp     .Lvec

    /* Reduce vector accumulators to scalars in xmm2/xmm3 */
.Lreduce:
    vextractf128 xmm4, ymm2, 1      /* upper half of A sum */
    vaddpd  xmm2, xmm2, xmm4        /* add lower + upper */
    vhaddpd xmm2, xmm2, xmm2        /* horizontal add: xmm2[0] = total A sum */

    vextractf128 xmm4, ymm3, 1      /* upper half of B sum */
    vaddpd  xmm3, xmm3, xmm4        /* add lower + upper */
    vhaddpd xmm3, xmm3, xmm3        /* horizontal add: xmm3[0] = total B sum */

    /* Scalar loop: process remaining columns (if any) */
.Lscalar:
    cmp     r11, rdi                /* compare j with n */
    jge     .Lstore                 /* if j >= n, exit scalar loop */

    vmovsd  xmm4, [r8 + r11*8]      /* load x[j] */
    vmovsd  xmm5, [rsi + r11*8]     /* load A[i][j] */
    vmulsd  xmm5, xmm5, xmm4        /* A * x */
    vaddsd  xmm2, xmm2, xmm5        /* accumulate A */

    vmovsd  xmm5, [rdx + r11*8]     /* load B[i][j] */
    vmulsd  xmm5, xmm5, xmm4        /* B * x */
    vaddsd  xmm3, xmm3, xmm5        /* accumulate B */

    inc     r11                     /* j++ */
    jmp     .Lscalar

    /* Store results for row i */
.Lstore:
    vmovsd  [rcx + r10*8], xmm2     /* tmp[i] = A-sum */
    vmulsd  xmm4, xmm2, xmm0        /* alpha * A-sum */
    vmulsd  xmm5, xmm3, xmm1        /* beta * B-sum */
    vaddsd  xmm4, xmm4, xmm5        /* alpha*A + beta*B */
    vmovsd  [r9 + r10*8], xmm4      /* y[i] = result */

    /* Advance to next row */
    inc     r10                     /* i++ */
    cmp     r10, rdi                /* compare i with n */
    jge     .Lend                   /* if i >= n, done */

    /* rsi += n*8, rdx += n*8 (row stride) */
    lea     rsi, [rsi + rdi*8]
    lea     rdx, [rdx + rdi*8]
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size gesummv, .-gesummv
