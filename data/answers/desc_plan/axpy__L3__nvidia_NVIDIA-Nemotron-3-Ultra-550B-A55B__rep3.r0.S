/*
 * axpy: y = a*x + y
 * x86-64 AVX2 implementation
 * System V AMD64 calling convention
 */
#include <linux/unistd.h>

.section .text
.balign 16
.globl axpy
.type axpy, @function

axpy:
    /* Arguments:
     *   rdi = n (long)
     *   xmm0 = a (double)
     *   rsi = x (const double*)
     *   rdx = y (double*)
     */

    /* Compute number of full vectors (n / 4) */
    mov     rcx, rdi            /* rcx = n */
    shr     rcx, 2              /* rcx = n / 4 */

    /* Broadcast scalar 'a' to all lanes of ymm0 */
    vbroadcastsd ymm0, xmm0

    /* Vector loop: process 4 doubles per iteration */
    test    rcx, rcx
    jz      .Lremainder

.Lvector_loop:
    vmovupd ymm1, [rsi]         /* load 4 doubles from x */
    vmulpd  ymm1, ymm1, ymm0    /* multiply by a */
    vaddpd  ymm1, ymm1, [rdx]   /* add y */
    vmovupd [rdx], ymm1         /* store result to y */
    add     rsi, 32             /* advance x by 32 bytes (4*8) */
    add     rdx, 32             /* advance y by 32 bytes */
    dec     rcx
    jnz     .Lvector_loop

.Lremainder:
    /* Handle remaining 0-3 elements */
    mov     rcx, rdi
    and     rcx, 3              /* rcx = n % 4 */
    test    rcx, rcx
    jz      .Ldone

.Lscalar_loop:
    movsd   xmm1, [rsi]         /* load x[i] */
    mulsd   xmm1, xmm0          /* multiply by a */
    addsd   xmm1, [rdx]         /* add y[i] */
    movsd   [rdx], xmm1         /* store to y[i] */
    add     rsi, 8              /* advance x by 8 bytes */
    add     rdx, 8              /* advance y by 8 bytes */
    dec     rcx
    jnz     .Lscalar_loop

.Ldone:
    ret

.size axpy, .-axpy
