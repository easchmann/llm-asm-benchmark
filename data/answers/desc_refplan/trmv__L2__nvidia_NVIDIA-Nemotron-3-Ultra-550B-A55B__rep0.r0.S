/* trmv.S -- lower triangular matrix-vector multiplication (y = L*x)
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * Uses AVX (256-bit) instructions. No AVX-512.
 */
#include <stddef.h>

.text
.globl trmv
.type trmv, @function
trmv:
        /* Registers on entry (System V AMD64 ABI):
         *   rdi = n (long)
         *   rsi = L (const double *)
         *   rdx = x (const double *)
         *   rcx = y (double *)
         *
         * Caller-saved registers used:
         *   rax  = row stride (8*n)
         *   r8   = row index i
         *   r9   = column index j
         *   r10  = i+1  (valid elements in current row)
         *   r11  = (i+1) & -4  (vector loop bound)
         *   ymm0 = vector accumulator (4 partial sums)
         *   ymm1 = temporary vector
         *   xmm0 = scalar accumulator after reduction
         *   xmm1 = temporary scalar product
         */

        /* Compute row stride = 8 * n */
        mov     rax, rdi
        shl     rax, 3                  /* rax = 8*n */

        xor     r8, r8                  /* i = 0 */

.outer_loop:
        cmp     r8, rdi                 /* if i >= n, done */
        jge     .end_outer

        /* r10 = i + 1 */
        lea     r10, [r8 + 1]

        /* r11 = (i + 1) & -4  (largest multiple of 4 <= i+1) */
        mov     r11, r10
        and     r11, -4

        /* Clear vector accumulator */
        vxorpd  ymm0, ymm0, ymm0

        xor     r9, r9                  /* j = 0 */

        /* Vector loop: process 4 elements per iteration while j < r11 */
        cmp     r9, r11
        jge     .vector_done

.vector_loop:
        vmovupd ymm1, [rsi + 8*r9]      /* load L[i, j..j+3] */
        vmulpd  ymm1, ymm1, [rdx + 8*r9]/* multiply by x[j..j+3] */
        vaddpd  ymm0, ymm0, ymm1        /* accumulate */
        add     r9, 4
        cmp     r9, r11
        jl      .vector_loop

.vector_done:
        /* Reduce ymm0 (4 partial sums) to a single scalar in xmm0 */
        vextractf128 xmm1, ymm0, 1      /* high 128 bits */
        vaddpd  xmm0, xmm0, xmm1        /* add low and high halves */
        vhaddpd xmm0, xmm0, xmm0        /* horizontal add -> sum in low 64 bits */

        /* Scalar loop for remaining elements (j from r9 to i) */
        cmp     r9, r10
        jge     .scalar_done

.scalar_loop:
        movsd   xmm1, [rsi + 8*r9]      /* L[i, j] */
        mulsd   xmm1, [rdx + 8*r9]      /* * x[j] */
        addsd   xmm0, xmm1              /* accumulate */
        inc     r9
        cmp     r9, r10
        jl      .scalar_loop

.scalar_done:
        /* Store y[i] = sum */
        movsd   [rcx + 8*r8], xmm0

        /* Advance to next row */
        inc     r8
        add     rsi, rax                /* rsi += 8*n (next row) */
        jmp     .outer_loop

.end_outer:
        vzeroupper                      /* clean up AVX state */
        ret

.size trmv, .-trmv
