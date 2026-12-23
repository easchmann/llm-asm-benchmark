/*
 * void scal(long n, double a, double *x)
 *
 * System V calling convention:
 *   %rdi  = n
 *   %xmm0 = a (double)
 *   %rsi  = x (pointer)
 *
 * Multiplies every element of x by a, in place.
 */

    .text
    .globl scal
    .type   scal, @function

scal:
    /*
     * Arguments:
     *   %rdi = n
     *   %xmm0 = a
     *   %rsi = x
     *
     * Save n to %rcx as loop counter.
     * %rsi already points to x.
     */
    mov     %rdi, %rcx          /* rcx = n, loop counter */

    /*
     * Check if n >= 4 for the main AVX loop.
     */
    cmp     $4, %rcx
    jl      .Ltail              /* If n < 4, skip to tail */

    /*
     * Main AVX loop: process 4 doubles per iteration.
     * Broadcast a to all 4 lanes of %ymm0.
     */
    vbroadcastsd  %xmm0, %ymm0  /* ymm0 = [a, a, a, a] */

.Lmain_loop:
    /*
     * Load 4 doubles from [rsi], multiply by ymm0, store back.
     */
    vmovupd   (%rsi), %ymm1     /* Load 4 doubles from x */
    vmulpd    %ymm0, %ymm1, %ymm1  /* x[i..i+3] *= a */
    vmovupd   %ymm1, (%rsi)     /* Store back */

    add     $32, %rsi           /* Advance pointer by 32 bytes (4 * 8) */
    sub     $4, %rcx            /* Decrement counter by 4 */

    /*
     * Check if we can do another iteration of the main loop.
     */
    cmp     $4, %rcx
    jge     .Lmain_loop

.Ltail:
    /*
     * Tail: process remaining 0, 1, 2, or 3 elements one by one.
     * %xmm0 still holds the scalar a.
     */
    test    %rcx, %rcx
    je      .Ldone              /* If 0 remaining, we're done */

.Ltail_loop:
    /*
     * Load one double, multiply by a, store back.
     */
    movsd   (%rsi), %xmm1       /* Load x[i] */
    mulsd   %xmm0, %xmm1        /* x[i] *= a */
    movsd   %xmm1, (%rsi)       /* Store back */

    add     $8, %rsi            /* Advance pointer by 8 bytes */
    dec     %rcx                /* Decrement counter */

    test    %rcx, %rcx
    jne     .Ltail_loop

.Ldone:
    /*
     * VEX-ENDBR64 is not needed; just return.
     * No callee-saved registers were used, no stack changes.
     */
    ret

    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
