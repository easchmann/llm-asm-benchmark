/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 (Linux) argument locations:
 *   rdi  = n     (long)
 *   xmm0 = a     (scalar double)
 *   rsi  = x     (const double *)
 *   rdx  = y     (double *)
 *
 * Computes:  for (i = 0; i < n; i++) y[i] = a * x[i] + y[i];
 *
 * Strategy: 256-bit AVX main loop (16 doubles/iter), 4-double AVX loop,
 * then a scalar AVX tail (0..3 elements). Uses only SSE2/AVX/AVX2
 * (no AVX-512), no calls, no callee-saved registers touched.
 */
        .text
        .globl  axpy
        .type   axpy, @function
        .p2align 4
axpy:
        /* Splat the scalar multiplier into every lane of ymm4. */
        vbroadcastsd    %xmm0, %ymm4        /* ymm4 = { a, a, a, a } (AVX2) */

        /* --- Main loop: 4 x 256-bit vectors = 16 doubles per iteration. ---
         * rdi = remaining element count, rsi = x cursor, rdx = y cursor.
         */
.Laxpy_loop16:
        cmpq    $16, %rdi
        jb      .Laxpy_vec4

        /* Block 0: offsets 0 */
        vmovupd    0(%rsi), %ymm0
        vmulpd     %ymm4,   %ymm0, %ymm0        /* a * x[i..i+3]        */
        vmovupd    0(%rdx), %ymm1
        vaddpd     %ymm1,   %ymm0, %ymm0        /* + y[i..i+3]          */
        vmovupd    %ymm0,   0(%rdx)

        /* Block 1: offsets 32 */
        vmovupd   32(%rsi), %ymm2
        vmulpd     %ymm4,   %ymm2, %ymm2
        vmovupd   32(%rdx), %ymm3
        vaddpd     %ymm3,   %ymm2, %ymm2
        vmovupd    %ymm2,  32(%rdx)

        /* Block 2: offsets 64 */
        vmovupd   64(%rsi), %ymm0
        vmulpd     %ymm4,   %ymm0, %ymm0
        vmovupd   64(%rdx), %ymm1
        vaddpd     %ymm1,   %ymm0, %ymm0
        vmovupd    %ymm0,  64(%rdx)

        /* Block 3: offsets 96 */
        vmovupd   96(%rsi), %ymm2
        vmulpd     %ymm4,   %ymm2, %ymm2
        vmovupd   96(%rdx), %ymm3
        vaddpd     %ymm3,   %ymm2, %ymm2
        vmovupd    %ymm2,  96(%rdx)

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16,  %rdi
        jmp     .Laxpy_loop16

        /* --- Secondary loop: 1 x 256-bit vector = 4 doubles per iteration. --- */
.Laxpy_vec4:
        .p2align 4
.Laxpy_loop4:
        cmpq    $4, %rdi
        jb      .Laxpy_tail

        vmovupd   (%rsi),  %ymm0
        vmulpd    %ymm4,   %ymm0, %ymm0
        vmovupd   (%rdx),  %ymm1
        vaddpd    %ymm1,   %ymm0, %ymm0
        vmovupd   %ymm0,   (%rdx)

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4,  %rdi
        jmp     .Laxpy_loop4

        /* --- Tail: up to 3 remaining elements, scalar SIMD. ---
         * The low 64-bit lane of ymm4 still holds the multiplier a.
         */
.Laxpy_tail:
        testq   %rdi, %rdi
        je      .Laxpy_done
.Laxpy_loop1:
        vmovsd    (%rsi),  %xmm1
        vmulsd    %xmm4,   %xmm1, %xmm1         /* a * x[i] */
        vaddsd    (%rdx),  %xmm1, %xmm1         /* + y[i]   */
        vmovsd    %xmm1,   (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1,  %rdi
        jne     .Laxpy_loop1

.Laxpy_done:
        vzeroupper
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
