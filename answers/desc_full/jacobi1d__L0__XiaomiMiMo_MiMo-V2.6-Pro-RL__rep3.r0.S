/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI : rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Only indices 1 .. n-2 of A and B are written; the boundary values
 * A[0], A[n-1], B[0], B[n-1] are never touched, and A/B (n doubles each)
 * never overlap.
 *
 * Inner sweep semantics (exactly the C expression, same operation order):
 *      D[i] = (S[i-1] + S[i] + S[i+1]) / 3.0
 * The division is done with an actual VDIVx so the results are bit-for-bit
 * identical to the plain C reference (no reciprocal-multiply fast path).
 *
 * AVX2 (256 bit) vectorisation: 4 interior points per vector iteration,
 * remainder handled with scalar SSE instructions.  Only caller-saved
 * registers (rdi, rsi, rdx, rcx, r8-r11, ymm0-ymm7) are used, so no
 * callee-saved registers need saving and no stack frame is required.
 */

        .text
        .globl  jacobi1d
        .p2align 4,,15
        .type   jacobi1d, @function
jacobi1d:
        testq   %rdi, %rdi                 /* tsteps <= 0 -> nothing to do */
        jle     .Lret

        movq    %rsi, %r8
        subq    $2, %r8                    /* r8 = n - 2 = # of interior points */
        jle     .Lret                      /* n < 3 -> nothing to do */

        vbroadcastsd .Lthree(%rip), %ymm7  /* ymm7 = [3.0 3.0 3.0 3.0] */

        .p2align 4
.Ltloop:

/* ------------------------------------------------------------------
 * sweep 1 :  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ,  i = 1 .. n-2
 * rdx = src (A), rcx = dst (B), r9 = byte offset of S[i-1]
 * ------------------------------------------------------------------ */
        xorl    %r9d, %r9d
        movq    %r8, %r10
        shrq    $2, %r10                   /* q = (n-2)/4 vector iterations */
        testq   %r10, %r10
        jz      .Lt1

        .p2align 4
.Lv1:
        vmovupd         (%rdx,%r9),   %ymm0      /* A[i-1 .. i+2] */
        vmovupd        8(%rdx,%r9),   %ymm1      /* A[i   .. i+3] */
        vmovupd        16(%rdx,%r9),  %ymm2      /* A[i+1 .. i+4] */
        vaddpd          %ymm1, %ymm0,  %ymm3
        vaddpd          %ymm2, %ymm3,  %ymm3
        vdivpd          %ymm7, %ymm3,  %ymm3
        vmovupd         %ymm3, 8(%rcx,%r9)       /* B[i .. i+3] */
        addq            $32, %r9
        decq            %r10
        jnz             .Lv1

.Lt1:
        movq    %r8, %r10
        andq    $3, %r10                   /* remaining scalar points */
        jz      .Lb1

.Ls1:
        vmovsd          (%rdx,%r9),   %xmm0
        vaddsd         8(%rdx,%r9),   %xmm0, %xmm0
        vaddsd        16(%rdx,%r9),   %xmm0, %xmm0
        vdivsd          %xmm7, %xmm0,  %xmm0
        vmovsd          %xmm0, 8(%rcx,%r9)
        addq            $8, %r9
        decq            %r10
        jnz             .Ls1

.Lb1:

/* ------------------------------------------------------------------
 * sweep 2 :  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ,  i = 1 .. n-2
 * here src = B (rcx), dst = A (rdx)
 * ------------------------------------------------------------------ */
        xorl    %r9d, %r9d
        movq    %r8, %r10
        shrq    $2, %r10
        testq   %r10, %r10
        jz      .Lt2

        .p2align 4
.Lv2:
        vmovupd         (%rcx,%r9),   %ymm0      /* B[i-1 .. i+2] */
        vmovupd        8(%rcx,%r9),   %ymm1      /* B[i   .. i+3] */
        vmovupd        16(%rcx,%r9),  %ymm2      /* B[i+1 .. i+4] */
        vaddpd          %ymm1, %ymm0,  %ymm3
        vaddpd          %ymm2, %ymm3,  %ymm3
        vdivpd          %ymm7, %ymm3,  %ymm3
        vmovupd         %ymm3, 8(%rdx,%r9)       /* A[i .. i+3] */
        addq            $32, %r9
        decq            %r10
        jnz             .Lv2

.Lt2:
        movq    %r8, %r10
        andq    $3, %r10
        jz      .Lb2

.Ls2:
        vmovsd          (%rcx,%r9),   %xmm0
        vaddsd         8(%rcx,%r9),   %xmm0, %xmm0
        vaddsd        16(%rcx,%r9),   %xmm0, %xmm0
        vdivsd          %xmm7, %xmm0,  %xmm0
        vmovsd          %xmm0, 8(%rdx,%r9)
        addq            $8, %r9
        decq            %r10
        jnz             .Ls2

.Lb2:
        decq    %rdi
        jnz     .Ltloop

        vzeroupper
.Lret:
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  8
.Lthree:
        .double 3.0
