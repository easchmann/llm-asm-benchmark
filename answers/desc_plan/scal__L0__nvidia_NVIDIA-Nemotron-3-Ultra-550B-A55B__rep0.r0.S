/*
 * scal: Scale a double-precision vector by a scalar.
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:
 *   n in %rdi, a in %xmm0, x in %rsi.
 * Uses AVX (256-bit) for the main loop, scalar AVX for the tail.
 */

.section .text
.globl scal
.type scal, @function
scal:
    /* Broadcast the scalar 'a' to all four lanes of YMM0. */
    vbroadcastsd %xmm0, %ymm0

    /* Save original n in %rax, compute vector iteration count (n/4) in %rdi. */
    mov %rdi, %rax
    shr $2, %rdi
    jz .Lscalar_loop           /* If n < 4, skip vector loop. */

.Lvector_loop:
    /* Load 4 doubles (32 bytes) from x. */
    vmovupd (%rsi), %ymm1
    /* Multiply by a (ymm1 = ymm1 * ymm0). */
    vmulpd %ymm1, %ymm0, %ymm1
    /* Store back to x. */
    vmovupd %ymm1, (%rsi)
    /* Advance pointer by 32 bytes (4 * 8). */
    add $32, %rsi
    /* Decrement vector counter and loop. */
    dec %rdi
    jnz .Lvector_loop

.Lscalar_loop:
    /* Remainder: n % 4 elements (0–3). */
    and $3, %rax
    jz .Ldone

.Lscalar_iter:
    /* Load one double (low 64 bits of xmm1). */
    vmovsd (%rsi), %xmm1
    /* Multiply by a (xmm1 = xmm1 * xmm0). */
    vmulsd %xmm1, %xmm0, %xmm1
    /* Store back. */
    vmovsd %xmm1, (%rsi)
    /* Advance by 8 bytes. */
    add $8, %rsi
    dec %rax
    jnz .Lscalar_iter

.Ldone:
    ret

.size scal, .-scal
