.section .text
.align 16
.globl scal
.type scal, @function
scal:
    /*
     * void scal(long n, double a, double *x)
     * System V AMD64 ABI:
     *   rdi = n (long)
     *   xmm1 = a (double)
     *   rdx = x (double *)
     */

    /* Broadcast scalar 'a' (in xmm1) to all 4 lanes of ymm0 */
    vbroadcastsd %xmm1, %ymm0

    /* Check if n < 4 to skip vector loop */
    cmpq $3, %rdi
    jl .L_scalar_loop

    /* Vector loop: process 4 doubles (32 bytes) per iteration */
.L_vector_loop:
    vmovupd (%rdx), %ymm1       /* Load 4 doubles */
    vmulpd %ymm0, %ymm1, %ymm1  /* Multiply by a */
    vmovupd %ymm1, (%rdx)       /* Store result */
    addq $32, %rdx              /* Advance pointer */
    subq $4, %rdi               /* Decrement count by 4 */
    cmpq $3, %rdi
    jge .L_vector_loop

    /* Scalar cleanup for remaining 0-3 elements */
.L_scalar_loop:
    testq %rdi, %rdi
    je .L_done

    /* Extract scalar 'a' to xmm2 for clean scalar ops */
    vmovq %xmm0, %xmm2

.L_scalar_iter:
    vmovsd (%rdx), %xmm1        /* Load double */
    vmulsd %xmm2, %xmm1, %xmm1  /* Multiply by a */
    vmovsd %xmm1, (%rdx)        /* Store result */
    addq $8, %rdx               /* Next element */
    subq $1, %rdi               /* Decrement count (sets flags) */
    jnz .L_scalar_iter

.L_done:
    vzeroupper                  /* Clear upper YMM state for ABI compliance */
    ret

.size scal, .-scal
