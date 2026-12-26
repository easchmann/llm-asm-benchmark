/* call-id: 980781 */
/*
 * axpy.S - y[i] = a * x[i] + y[i]   (double precision, x86-64 Linux)
 *
 *   void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 registers on entry:
 *     %rdi = n      (long)
 *     %xmm0 = a     (double)
 *     %rsi = x      (const double *)
 *     %rdx = y      (double *)
 *
 * Only SSE2/AVX-class instructions are used (no AVX2, no FMA, no AVX-512):
 *   - main loop: 8 doubles per iteration with 256-bit AVX vectors,
 *   - one extra 4-wide AVX step when (n & 3) >= 4,
 *   - scalar VEX tail for the remaining 1-3 elements.
 * Leaf function: no calls, y is updated in place, x/y never overlap.
 */

        .text
        .globl  axpy
        .type   axpy, @function
        .p2align 4
axpy:
        /* Defensive guard (spec says n >= 1, but stay safe for n <= 0). */
        testq   %rdi, %rdi
        jle     .Lempty

        /* Save scalar a on the stack and broadcast it to all 4 lanes.
           VBROADCASTSD with a memory source needs only base AVX.      */
        subq    $8, %rsp
        vmovsd  %xmm0, (%rsp)
        vbroadcastsd (%rsp), %ymm1          /* ymm1 = { a, a, a, a }        */

        /* %r8 = n & ~7 (limit of 8-wide loop), %r9 = n & ~3 (4-wide). */
        movq    %rdi, %r8
        andq    $-8, %r8
        movq    %rdi, %r9
        andq    $-4, %r9

        xorl    %ecx, %ecx                  /* i = 0 (element index)        */

        .p2align 4
.Lloop8:
        cmpq    %r8, %rcx                   /* while (i < limit8)           */
        jae     .Lloop4
        vmovupd (%rsi,%rcx,8), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2         /* a * x[i .. i+3]              */
        vaddpd  (%rdx,%rcx,8), %ymm2, %ymm2 /* + y[i .. i+3]                */
        vmovupd %ymm2, (%rdx,%rcx,8)
        vmovupd 32(%rsi,%rcx,8), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3         /* a * x[i+4 .. i+7]            */
        vaddpd  32(%rdx,%rcx,8), %ymm3, %ymm3
        vmovupd %ymm3, 32(%rdx,%rcx,8)
        addq    $8, %rcx
        jmp     .Lloop8

        .p2align 4
.Lloop4:
        cmpq    %r9, %rcx                   /* while (i < limit4)           */
        jae     .Ltail
        vmovupd (%rsi,%rcx,8), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2         /* a * x[i .. i+3]              */
        vaddpd  (%rdx,%rcx,8), %ymm2, %ymm2 /* + y[i .. i+3]                */
        vmovupd %ymm2, (%rdx,%rcx,8)
        addq    $4, %rcx
        jmp     .Lloop4

        .p2align 4
.Ltail:
        cmpq    %rdi, %rcx                  /* while (i < n): scalar tail   */
        jae     .Ldone
        vmovsd  (%rsi,%rcx,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2         /* a * x[i]                     */
        vaddsd  (%rdx,%rcx,8), %xmm2, %xmm2 /* + y[i]                       */
        vmovsd  %xmm2, (%rdx,%rcx,8)
        incq    %rcx
        jmp     .Ltail

.Ldone:
        addq    $8, %rsp
        vzeroupper
        ret

.Lempty:
        ret

        .size   axpy, .-axpy

        /* Mark the stack as non-executable. */
        .section .note.GNU-stack,"",@progbits
