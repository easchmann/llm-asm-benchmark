/*
 * void scal(long n, double a, double *x)
 * Multiply every element of x by a, in place.
 * x has n elements. n >= 1.
 * System V AMD64 ABI:
 *   RDI = n (1st integer arg)
 *   XMM0 = a (1st FP arg)
 *   RDX = x (2nd integer/pointer arg)
 */

.section .text
.align 16
.globl scal
.type scal, @function

scal:
    /* Arguments:
     *   rdi = n (long)
     *   xmm0 = a (double)
     *   rdx = x (double *)
     */

    testq %rdi, %rdi
    jle .L_return          /* n <= 0, nothing to do (though problem says n >= 1) */

    /* Broadcast scalar 'a' to all lanes of a YMM register */
    vbroadcastsd %xmm0, %ymm0

    /* Use rcx as element index, process 4 doubles (32 bytes) per iteration */
    xorq %rcx, %rcx        /* rcx = 0 */

.L_vector_loop:
    /* Check if at least 4 elements remain: rcx <= n - 4 */
    leaq -4(%rdi), %rax    /* rax = n - 4 */
    cmpq %rcx, %rax
    jl .L_scalar_loop      /* if rcx > n-4, less than 4 elements left */

    /* Load 4 doubles (32 bytes) from x + rcx*8 */
    vmovupd (%rdx,%rcx,8), %ymm1

    /* Multiply by broadcasted a */
    vmulpd %ymm0, %ymm1, %ymm1

    /* Store back */
    vmovupd %ymm1, (%rdx,%rcx,8)

    /* Increment index by 4 */
    addq $4, %rcx
    jmp .L_vector_loop

.L_scalar_loop:
    /* Process remaining 0-3 elements with scalar code */
    cmpq %rdi, %rcx
    jge .L_return

    /* Scalar multiply: load, mulsd, store */
    movsd (%rdx,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx,%rcx,8)

    incq %rcx
    jmp .L_scalar_loop

.L_return:
    vzeroupper               /* Good practice after AVX code before returning to legacy SSE code */
    ret

.size scal, .-scal
