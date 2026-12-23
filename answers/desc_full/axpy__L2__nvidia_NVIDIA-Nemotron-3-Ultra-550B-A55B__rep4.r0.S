.section .text
.globl axpy
.type axpy, @function
axpy:
    /* 
     * System V AMD64 ABI calling convention:
     * RDI = n (long)
     * XMM0 = a (double)
     * RSI = x (const double *)
     * RDX = y (double *)
     */

    /* Broadcast scalar 'a' to all 4 lanes of YMM0 */
    vbroadcastsd ymm0, xmm0

    /* Vectorized loop: process 4 doubles (32 bytes) per iteration */
    mov     rax, rdi            /* rax = n */
    shr     rax, 2              /* rax = n / 4 */
    test    rax, rax
    jz      .Lremainder         /* Skip vector loop if n < 4 */

.Lvec_loop:
    vmovupd ymm1, [rsi]         /* Load 4 elements from x (unaligned) */
    vmulpd  ymm1, ymm1, ymm0    /* ymm1 = a * x */
    vaddpd  ymm1, ymm1, [rdx]   /* ymm1 += y */
    vmovupd [rdx], ymm1         /* Store 4 elements to y (unaligned) */

    add     rsi, 32             /* Advance x pointer by 4*8 bytes */
    add     rdx, 32             /* Advance y pointer by 4*8 bytes */
    dec     rax
    jnz     .Lvec_loop

    /* Scalar remainder loop: process remaining 0-3 elements */
.Lremainder:
    and     rdi, 3              /* rdi = n % 4 */
    jz      .Lend               /* No remainder */

.Lscalar_loop:
    movsd   xmm1, [rsi]         /* Load x[i] */
    mulsd   xmm1, xmm0          /* xmm1 = a * x[i] (xmm0 low 64 bits hold 'a') */
    addsd   xmm1, [rdx]         /* xmm1 += y[i] */
    movsd   [rdx], xmm1         /* Store y[i] */

    add     rsi, 8              /* Advance pointers by 8 bytes */
    add     rdx, 8
    dec     rdi
    jnz     .Lscalar_loop

.Lend:
    ret

.size axpy, .-axpy
