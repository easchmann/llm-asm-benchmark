/*
 * scal.S
 *
 * void scal(long n, double a, double *x)
 *
 * Computes x[i] *= a for i = 0 .. n-1, in place.
 *
 * System V AMD64 arguments:
 *     %rdi  = n      (long)
 *     %xmm0 = a      (double in the low 64 bits)
 *     %rsi  = x      (double *, n elements)
 *
 * Uses only VEX-encoded AVX instructions (no AVX-512).
 * All loads/stores are unaligned-safe (vmovupd / vmovsd).
 *
 * Structure:
 *     1) 8 doubles per iteration (two YMM registers, unrolled)
 *     2) 4 doubles per iteration (one YMM)
 *     3) 2 doubles per iteration (one XMM)
 *     4) scalar step for the final odd element
 */

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function

scal:
        /* ---- Broadcast a: %ymm0 = [a, a, a, a] ----------------------- */
        vmovddup    %xmm0, %xmm0                /* %xmm0 = [a, a]        */
        vinsertf128 $1, %xmm0, %ymm0, %ymm0     /* %ymm0 = [a, a, a, a]  */

        /* ---- Main loop: 8 doubles per iteration ---------------------- */
.Lloop8:
        cmpq    $8, %rdi
        jl      .Lloop4                    /* fewer than 8 elements left   */
        vmovupd (%rsi), %ymm1
        vmovupd 32(%rsi), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm1, (%rsi)
        vmovupd %ymm2, 32(%rsi)
        addq    $64, %rsi
        subq    $8, %rdi
        jmp     .Lloop8

        /* ---- 4 doubles per iteration --------------------------------- */
.Lloop4:
        cmpq    $4, %rdi
        jl      .Lloop2                    /* fewer than 4 elements left   */
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        subq    $4, %rdi
        jmp     .Lloop4

        /* ---- 2 doubles per iteration --------------------------------- */
.Lloop2:
        cmpq    $2, %rdi
        jl      .Ltail                     /* fewer than 2 elements left   */
        vmovupd (%rsi), %xmm1
        vmulpd  %xmm0, %xmm1, %xmm1
        vmovupd %xmm1, (%rsi)
        addq    $16, %rsi
        subq    $2, %rdi
        jmp     .Lloop2

        /* ---- Final odd element --------------------------------------- */
.Ltail:
        cmpq    $1, %rdi
        jl      .Ldone
        vmulsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal

        /* Mark stack as non-executable */
        .section .note.GNU-stack, "", @progbits
