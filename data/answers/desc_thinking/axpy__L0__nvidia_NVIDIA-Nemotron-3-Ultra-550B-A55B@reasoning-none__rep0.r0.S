#include <x86intrin.h>

.section .text
.balign 16
.globl axpy
.type axpy, @function

axpy:
    /* Function arguments (System V AMD64 ABI):
     *   RDI = n (long, 64-bit integer)
     *   XMM0 = a (double)
     *   RSI = x (const double *)
     *   RDX = y (double *)
     *
     * Strategy:
     * 1. Broadcast 'a' into a full YMM register.
     * 2. Process 4 elements at a time using AVX (256-bit / 4 doubles) while n >= 4.
     * 3. Process remaining 0-3 elements using scalar SSE2 instructions.
     * 4. Use vzeroupper before returning to avoid AVX-SSE transition penalty.
     */

    /* Check if n < 4, jump to scalar cleanup if so */
    cmp $3, %rdi
    jbe .L_scalar_cleanup

    /* Broadcast scalar 'a' from xmm0 to all 4 lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

.L_vector_loop:
    /* Load 4 doubles from x (unaligned) */
    vmovupd (%rsi), %ymm1
    /* Load 4 doubles from y (unaligned) */
    vmovupd (%rdx), %ymm2
    /* ymm1 = a * x */
    vmulpd %ymm0, %ymm1, %ymm1
    /* ymm1 = a*x + y */
    vaddpd %ymm2, %ymm1, %ymm1
    /* Store result back to y */
    vmovupd %ymm1, (%rdx)

    /* Advance pointers by 4 * 8 = 32 bytes */
    add $32, %rsi
    add $32, %rdx
    /* Decrement n by 4 */
    sub $4, %rdi
    /* Loop while n >= 4 */
    cmp $3, %rdi
    ja .L_vector_loop

    /* Check if any remainder elements exist (n == 0, 1, 2, or 3) */
    test %rdi, %rdi
    je .L_exit

.L_scalar_cleanup:
    /* Scalar loop for remaining 1-3 elements (or all if n < 4 initially).
     * xmm0 still holds 'a' in the low 64 bits.
     */
.L_scalar_loop:
    /* Load x[i] */
    vmovsd (%rsi), %xmm1
    /* Load y[i] */
    vmovsd (%rdx), %xmm2
    /* xmm1 = a * x[i] */
    vmulsd %xmm0, %xmm1, %xmm1
    /* xmm1 += y[i] */
    vaddsd %xmm2, %xmm1, %xmm1
    /* Store result */
    vmovsd %xmm1, (%rdx)

    /* Advance pointers by 8 bytes */
    add $8, %rsi
    add $8, %rdx
    /* Decrement counter */
    dec %rdi
    jnz .L_scalar_loop

.L_exit:
    /* Clean up upper YMM state to avoid AVX-SSE transition penalties for caller */
    vzeroupper
    ret

.size axpy, .-axpy
