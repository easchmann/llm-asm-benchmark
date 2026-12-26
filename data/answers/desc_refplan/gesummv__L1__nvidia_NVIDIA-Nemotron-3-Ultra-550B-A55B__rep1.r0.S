/* gesummv.S - AVX2 implementation of the GESUMMV kernel */
#include <stddef.h>

.text
.global gesummv
.type   gesummv, @function
.align 16

gesummv:
        /* Arguments (System V AMD64 ABI):
         *   rdi = n
         *   xmm0 = alpha
         *   xmm1 = beta
         *   rsi = A (row-major, n x n)
         *   rdx = B (row-major, n x n)
         *   rcx = tmp (scratch, n elements)
         *   r8  = x (input vector, n elements)
         *   r9  = y (output vector, n elements)
         */

        /* rax = n rounded down to a multiple of 4 */
        mov     rax, rdi
        and     rax, -4                /* rax = n & -4 */

        /* r10 = row index i */
        xor     r10, r10               /* i = 0 */

.Louter:
        cmp     r10, rdi
        jge     .Lend                  /* if i >= n, done */

        /* Clear accumulators for A and B */
        vxorpd  ymm2, ymm2, ymm2       /* ymm2 = 0 (A accumulator) */
        vxorpd  ymm3, ymm3, ymm3       /* ymm3 = 0 (B accumulator) */

        /* r11 = column index j */
        xor     r11, r11               /* j = 0 */

.Lvec:
        cmp     r11, rax
        jge     .Lscalar               /* if j >= n_rounded, exit vector loop */

        /* Load 4 elements of x */
        vmovupd ymm4, [r8 + 8*r11]     /* ymm4 = x[j..j+3] */

        /* A part: ymm2 += A[i][j..j+3] * x[j..j+3] */
        vmovupd ymm5, [rsi + 8*r11]    /* ymm5 = A row elements */
        vfmadd231pd ymm2, ymm4, ymm5   /* ymm2 = ymm2 + ymm4 * ymm5 */

        /* B part: ymm3 += B[i][j..j+3] * x[j..j+3] */
        vmovupd ymm5, [rdx + 8*r11]    /* ymm5 = B row elements */
        vfmadd231pd ymm3, ymm4, ymm5   /* ymm3 = ymm3 + ymm4 * ymm5 */

        add     r11, 4                 /* j += 4 */
        jmp     .Lvec

.Lscalar:
        /* Horizontal reduction of ymm2 (A accumulator) to a scalar in xmm2 */
        vextractf128 xmm4, ymm2, 1     /* xmm4 = upper half of ymm2 */
        vaddpd  xmm2, xmm2, xmm4       /* xmm2 = lower + upper (two partial sums) */
        vhaddpd xmm2, xmm2, xmm2       /* xmm2[63:0] = sum of the two partials */

        /* Horizontal reduction of ymm3 (B accumulator) to a scalar in xmm3 */
        vextractf128 xmm4, ymm3, 1
        vaddpd  xmm3, xmm3, xmm4
        vhaddpd xmm3, xmm3, xmm3

        /* Scalar loop for remaining columns (j from n_rounded to n-1) */
        cmp     r11, rdi
        jge     .Lscalar_done

.Lscalar_loop:
        /* Load x[j] */
        vmovsd  xmm4, [r8 + 8*r11]

        /* A part */
        vmovsd  xmm5, [rsi + 8*r11]
        vmulsd  xmm5, xmm5, xmm4
        vaddsd  xmm2, xmm2, xmm5

        /* B part */
        vmovsd  xmm5, [rdx + 8*r11]
        vmulsd  xmm5, xmm5, xmm4
        vaddsd  xmm3, xmm3, xmm5

        inc     r11
        cmp     r11, rdi
        jl      .Lscalar_loop

.Lscalar_done:
        /* tmp[i] = A-sum */
        vmovsd  [rcx + 8*r10], xmm2

        /* y[i] = alpha * tmp[i] + beta * B-sum */
        vmulsd  xmm4, xmm0, xmm2       /* xmm4 = alpha * A-sum */
        vfmadd213sd xmm4, xmm1, xmm3   /* xmm4 += beta * B-sum */
        vmovsd  [r9 + 8*r10], xmm4

        /* Advance row pointers by n * sizeof(double) = 8*n bytes */
        lea     rsi, [rsi + rdi*8]     /* A += 8*n */
        lea     rdx, [rdx + rdi*8]     /* B += 8*n */

        inc     r10                    /* i++ */
        jmp     .Louter

.Lend:
        vzeroupper
        ret

.size   gesummv, .-gesummv
