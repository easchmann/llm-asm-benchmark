/*
 *  void axpy(long n, double a, const double *x, double *y);
 *
 *  Computes y[i] = a*x[i] + y[i] for i = 0 .. n-1.
 *
 *  System V AMD64 ABI:  rdi = n, xmm0 = a, rsi = x, rdx = y
 *
 *  Uses only SSE2-compatible scalar ops plus AVX/AVX2 (256-bit) packed
 *  double ops.  No AVX-512, no calls to other functions.
 *  Unaligned vector loads/stores are used so any pointer alignment works.
 */

        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function
axpy:
        /* broadcast a into all four lanes of ymm0;
         * lane 0 still holds the scalar a for the tail loop. */
        vbroadcastsd    %xmm0, %ymm0

        movq    %rdi, %r8             /* r8  = n  */
        movq    %rsi, %rax            /* rax = x  */
        movq    %rdx, %rcx            /* rcx = y  */

        /* ---- main loop: 8 doubles (two ymm vectors) per iteration ---- */
        movq    %r8, %r9
        shrq    $3, %r9               /* n / 8 */
        je      .Lrem4

        .p2align 4
.Lloop8:
        vmovupd (%rax), %ymm1
        vmovupd 32(%rax), %ymm2
        vmovupd (%rcx), %ymm3
        vmovupd 32(%rcx), %ymm4

        vmulpd  %ymm0, %ymm1, %ymm1   /* ymm1 = a*x[i..i+3]   */
        vmulpd  %ymm0, %ymm2, %ymm2   /* ymm2 = a*x[i+4..i+7] */
        vaddpd  %ymm3, %ymm1, %ymm1   /* ymm1 = y[i..i+3]   + ... */
        vaddpd  %ymm4, %ymm2, %ymm2   /* ymm2 = y[i+4..i+7] + ... */

        vmovupd %ymm1, (%rcx)
        vmovupd %ymm2, 32(%rcx)

        addq    $64, %rax
        addq    $64, %rcx
        decq    %r9
        jnz     .Lloop8

        /* ---- one 4-double vector chunk, if 4 elements remain ---- */
.Lrem4:
        movq    %r8, %r9
        andq    $4, %r9
        je      .Lscalar

        vmovupd (%rax), %ymm1
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rcx)

        addq    $32, %rax
        addq    $32, %rcx

        /* ---- scalar tail: at most 3 elements remain ---- */
.Lscalar:
        movq    %r8, %r9
        andq    $3, %r9
        je      .Ldone

.Lloop1:
        vmovsd  (%rax), %xmm1
        vmovsd  (%rcx), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx)

        addq    $8, %rax
        addq    $8, %rcx
        decq    %r9
        jnz     .Lloop1

.Ldone:
        vzeroupper                    /* avoid AVX/SSE mixing penalties in caller */
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
