/* gesummv.S - AVX implementation of gesummv */
#include <sys/asm.h>

.text
.global gesummv
.type   gesummv, @function

/* void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y) */
gesummv:
        /* rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
         * xmm0 = alpha, xmm1 = beta */

        mov     rax, rdi                /* rax = n */
        and     rax, -4                 /* rax = n & -4 (multiple of 4) */

        xor     r10, r10                /* i = 0 */

.Louter:
        cmp     r10, rdi                /* if i >= n break */
        jge     .Lend_outer

        vxorpd  ymm2, ymm2, ymm2        /* clear A accumulator */
        vxorpd  ymm3, ymm3, ymm3        /* clear B accumulator */

        xor     r11, r11                /* j = 0 */

.Lvec_loop:
        cmp     r11, rax                /* if j >= n_mul4 break */
        jge     .Lvec_done

        vmovupd ymm4, [r8 + r11*8]      /* load x[j..j+3] */

        vmovupd ymm5, [rsi + r11*8]     /* load A[i][j..j+3] */
        vmulpd  ymm5, ymm5, ymm4
        vaddpd  ymm2, ymm2, ymm5

        vmovupd ymm5, [rdx + r11*8]     /* load B[i][j..j+3] */
        vmulpd  ymm5, ymm5, ymm4
        vaddpd  ymm3, ymm3, ymm5

        add     r11, 4
        jmp     .Lvec_loop

.Lvec_done:
        /* reduce ymm2 -> scalar in xmm2 */
        vextractf128 xmm4, ymm2, 1
        vaddpd  xmm2, xmm2, xmm4
        vhaddpd xmm2, xmm2, xmm2        /* xmm2[0] = sum of 4 lanes */

        /* reduce ymm3 -> scalar in xmm3 */
        vextractf128 xmm4, ymm3, 1
        vaddpd  xmm3, xmm3, xmm4
        vhaddpd xmm3, xmm3, xmm3

        /* scalar tail j = rax .. n-1 */
        mov     r11, rax
.Lscalar_loop:
        cmp     r11, rdi
        jge     .Lscalar_done

        vmovsd  xmm4, [r8 + r11*8]      /* x[j] */

        vmovsd  xmm5, [rsi + r11*8]     /* A[i][j] */
        vmulsd  xmm5, xmm5, xmm4
        vaddsd  xmm2, xmm2, xmm5

        vmovsd  xmm5, [rdx + r11*8]     /* B[i][j] */
        vmulsd  xmm5, xmm5, xmm4
        vaddsd  xmm3, xmm3, xmm5

        inc     r11
        jmp     .Lscalar_loop

.Lscalar_done:
        /* tmp[i] = A_sum */
        vmovsd  [rcx + r10*8], xmm2

        /* y[i] = alpha*A_sum + beta*B_sum */
        vmulsd  xmm4, xmm0, xmm2        /* alpha * A_sum */
        vmulsd  xmm5, xmm1, xmm3        /* beta  * B_sum */
        vaddsd  xmm4, xmm4, xmm5
        vmovsd  [r9 + r10*8], xmm4

        inc     r10                     /* i++ */

        /* advance row pointers by 8*n bytes */
        lea     rsi, [rsi + rdi*8]
        lea     rdx, [rdx + rdi*8]

        jmp     .Louter

.Lend_outer:
        vzeroupper
        ret

.size gesummv, .-gesummv
