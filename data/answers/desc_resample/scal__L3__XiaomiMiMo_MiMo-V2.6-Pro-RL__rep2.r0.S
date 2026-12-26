/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 calling convention:
 *   n   -> %rdi   (signed 64-bit count, >= 1 per spec)
 *   a   -> %xmm0  (double scalar)
 *   x   -> %rsi   (double *data, updated in place)
 *
 * Computes:  for (i = 0; i < n; ++i) x[i] *= a;
 *
 * Uses AVX (256-bit) for the main loop, 128-bit SSE-style ops and a
 * scalar step for the tail.  No AVX-512, no function calls.
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        testq   %rdi, %rdi              /* defensive: n <= 0 -> nothing to do */
        jle     .Lexit

        vbroadcastsd %xmm0, %ymm15      /* ymm15 = (a, a, a, a) */

        movq    %rsi, %rdx              /* running pointer over x          */
        movq    %rdi, %rcx              /* number of elements still to do  */

        cmpq    $4, %rcx
        jb      .Lrest                  /* < 4 elements: go straight to tail */

        .p2align 4
.Lloop4:                                /* main loop: 4 doubles (32 bytes) */
        vmovupd (%rdx), %ymm14
        vmulpd  %ymm15, %ymm14, %ymm14
        vmovupd %ymm14, (%rdx)
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lloop4

.Lrest:                                 /* rcx in 0..3 here */
        cmpq    $2, %rcx
        jb      .Llast

        vmovupd (%rdx), %xmm14          /* 2 doubles (16 bytes) */
        vmulpd  %xmm15, %xmm14, %xmm14
        vmovupd %xmm14, (%rdx)
        addq    $16, %rdx
        subq    $2, %rcx

.Llast:                                 /* rcx in 0..1 here */
        testq   %rcx, %rcx
        je      .Ldone
        vmulsd  (%rdx), %xmm15, %xmm14  /* last single element */
        vmovsd  %xmm14, (%rdx)

.Ldone:
        vzeroupper                      /* avoid AVX->SSE transition penalty */
.Lexit:
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
