/* 
 * void scal(long n, double a, double *x)
 * x = a * x  (in-place scaling of vector x of length n by scalar a)
 * 
 * Calling convention (System V AMD64):
 *   RDI = n (element count)
 *   XMM0 = a (scalar)
 *   RSI = x (pointer to array)
 */

.section .text
.globl scal
.type scal, @function
scal:
    /* Broadcast scalar 'a' from xmm0 to all four lanes of ymm0 */
    vbroadcastsd    %xmm0, %ymm0

    /* Vector loop: process 4 doubles per iteration (256-bit) */
    mov     %rdi, %rcx            /* rcx = n */
    shr     $2, %rcx              /* rcx = n / 4 */
    test    %rcx, %rcx
    jz      .L_scalar_loop        /* if n < 4, skip vector loop */

.L_vector_loop:
    vmovupd (%rsi), %ymm1         /* load 4 doubles (unaligned) */
    vmulpd  %ymm0, %ymm1, %ymm1   /* multiply by broadcasted 'a' */
    vmovupd %ymm1, (%rsi)         /* store back (unaligned) */
    add     $32, %rsi             /* advance pointer by 4*8 = 32 bytes */
    dec     %rcx
    jnz     .L_vector_loop

    /* Scalar loop: handle remaining 0-3 elements */
.L_scalar_loop:
    mov     %rdi, %rcx            /* rcx = n */
    and     $3, %rcx              /* rcx = n % 4 */
    test    %rcx, %rcx
    jz      .L_done               /* no remainder */

.L_scalar_iter:
    vmovsd  (%rsi), %xmm1         /* load 1 double */
    vmulsd  %xmm0, %xmm1, %xmm1   /* multiply by 'a' (low 64 bits of xmm0) */
    vmovsd  %xmm1, (%rsi)         /* store back */
    add     $8, %rsi              /* advance pointer by 8 bytes */
    dec     %rcx
    jnz     .L_scalar_iter

.L_done:
    ret

.size scal, .-scal
