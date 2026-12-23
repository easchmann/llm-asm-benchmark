.section .text
.globl axpy
.type axpy, @function
axpy:
    /* 
     * System V AMD64 ABI calling convention:
     * %rdi = n (long)
     * %xmm0 = a (double)
     * %rsi = x (const double *)
     * %rdx = y (double *)
     */

    /* Broadcast scalar 'a' to all 4 lanes of %ymm0 */
    vbroadcastsd %xmm0, %xmm0      /* %xmm0 = [a, a] */
    vbroadcastf128 %xmm0, %ymm0    /* %ymm0 = [a, a, a, a] */

    /* Vectorized loop: process 4 doubles (32 bytes) per iteration */
    mov    %rdi, %rax              /* %rax = n */
    shr    $2, %rax                /* %rax = n / 4 */
    test   %rax, %rax
    jz     .Lremainder             /* Skip vector loop if n < 4 */

.Lvec_loop:
    vmovupd (%rsi), %ymm1          /* Load 4 elements from x (unaligned) */
    vmulpd  %ymm0, %ymm1, %ymm1    /* %ymm1 = a * x */
    vaddpd  (%rdx), %ymm1, %ymm1   /* %ymm1 += y */
    vmovupd %ymm1, (%rdx)          /* Store 4 elements to y (unaligned) */

    add    $32, %rsi               /* Advance x pointer by 4*8 bytes */
    add    $32, %rdx               /* Advance y pointer by 4*8 bytes */
    dec    %rax
    jnz    .Lvec_loop

    /* Scalar remainder loop: process remaining 0-3 elements */
.Lremainder:
    and    $3, %rdi                /* %rdi = n % 4 */
    jz     .Lend                   /* No remainder */

.Lscalar_loop:
    movsd  (%rsi), %xmm1           /* Load x[i] */
    mulsd  %xmm0, %xmm1            /* %xmm1 = a * x[i] (low 64 bits of %xmm0 hold 'a') */
    addsd  (%rdx), %xmm1           /* %xmm1 += y[i] */
    movsd  %xmm1, (%rdx)           /* Store y[i] */

    add    $8, %rsi                /* Advance pointers by 8 bytes */
    add    $8, %rdx
    dec    %rdi
    jnz    .Lscalar_loop

.Lend:
    ret

.size axpy, .-axpy
