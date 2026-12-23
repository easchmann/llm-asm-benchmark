.section .text
.align 16
.globl scal
.type scal, @function
scal:
    /* 
     * void scal(long n, double a, double *x)
     * System V AMD64 ABI:
     *   rdi = n (long)
     *   rsi = a (double) - passed in XMM1
     *   rdx = x (double *)
     */

    /* Broadcast scalar 'a' to all lanes of YMM0 (4 doubles) */
    vbroadcastsd %xmm1, %ymm0

    /* Test if n < 4 to skip vector loop */
    cmpq $3, %rdi
    jl .L_scalar_loop

    /* Vector loop: process 4 doubles per iteration */
.L_vector_loop:
    /* Load 4 doubles from x */
    vmovupd (%rdx), %ymm1
    /* Multiply by a */
    vmulpd %ymm0, %ymm1, %ymm1
    /* Store back to x */
    vmovupd %ymm1, (%rdx)
    /* Advance pointer by 4*8 = 32 bytes */
    addq $32, %rdx
    /* Decrement counter by 4 */
    subq $4, %rdi
    /* Continue if n >= 4 */
    cmpq $3, %rdi
    jge .L_vector_loop

    /* Scalar cleanup for remaining 0-3 elements */
.L_scalar_loop:
    testq %rdi, %rdi
    je .L_done

.L_scalar_iter:
    /* Load single double */
    vmovsd (%rdx), %xmm1
    /* Multiply by a (in xmm1 originally, but ymm0[0] has a) */
    vmulsd %xmm0, %xmm1, %xmm1
    /* Store back */
    vmovsd %xmm1, (%rdx)
    /* Next element */
    addq $8, %rdx
    decq %rdi
    jne .L_scalar_iter

.L_done:
    /* Clear upper halves of YMM registers for ABI compliance (VZEROUPPER) */
    vzeroupper
    ret

.size scal, .-scal
