/* ------------------------------------------------------------------
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * Two 3-point Jacobi sweeps per time step (interior points 1..n-2):
 *
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 *
 * A and B hold n doubles each, they do not overlap.  The boundary
 * elements 0 and n-1 are never written and only read as operands.
 *
 * x86-64 Linux, System V ABI, AT&T syntax.  AVX (256-bit) is used,
 * no AVX-512.  No other function is called and no stack is used.
 *
 * Register plan (all caller saved):
 *   rdi = tsteps                       (outer loop counter)
 *   rsi = n
 *   r8  = A base                       r9  = B base
 *   ymm3 = 3.0 (broadcast over 4 lanes)
 * ------------------------------------------------------------------ */

        .section .rodata
        .align 8
.Lthree:
        .double 3.0

        .text

/* ------------------------------------------------------------------
 * SWEEP src, dst
 *   dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0   for i = 1..n-2
 *
 * The interior index range [1, n-2] is processed with AVX vectors of
 * 4 doubles.  Only complete groups of 4 points are vectorised, so all
 * loads stay inside [0, n-1]; the remaining (n-2)&3 points are done
 * with a scalar tail loop.
 * ------------------------------------------------------------------ */
        .macro SWEEP src, dst

        movq    %rsi, %rax
        subq    $2, %rax                /* rax = count = n - 2                */
        movq    %rax, %r10
        andq    $-4, %r10               /* r10 = 4*floor(count/4) = vector n  */

        leaq    8(\src), %r11           /* r11 = &src[1]                      */
        leaq    8(\dst), %rcx           /* rcx = &dst[1]                      */

        /* ---- vector body: 4 points per iteration ------------------- */
        movq    %r10, %rdx
        shrq    $2, %rdx                /* vector iteration count             */
        jz      .Lnovec\@

        .p2align 4
.Lvloop\@:
        vmovupd -8(%r11), %ymm0         /* src[i-1 .. i+2]                    */
        vmovupd (%r11),   %ymm1         /* src[i   .. i+3]                    */
        vmovupd 8(%r11),  %ymm2         /* src[i+1 .. i+4]                    */
        vaddpd  %ymm1, %ymm0, %ymm0     /* (src[i-1]+src[i])+...              */
        vaddpd  %ymm2, %ymm0, %ymm0     /* ... +src[i+1] for the 4 points     */
        vdivpd  %ymm3, %ymm0, %ymm0     /* / 3.0                              */
        vmovupd %ymm0, (%rcx)           /* dst[i .. i+3]                      */
        addq    $32, %r11
        addq    $32, %rcx
        decq    %rdx
        jnz     .Lvloop\@

.Lnovec\@:
        /* ---- scalar tail: (n-2) & 3 points ------------------------- */
        movq    %rax, %rdx
        subq    %r10, %rdx              /* remaining points                   */
        jz      .Ltaildone\@

        .p2align 4
.Ltail\@:
        vmovsd  -8(%r11), %xmm0
        vaddsd  (%r11), %xmm0, %xmm0
        vaddsd  8(%r11), %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0     /* / 3.0                              */
        vmovsd  %xmm0, (%rcx)
        addq    $8, %r11
        addq    $8, %rcx
        decq    %rdx
        jnz     .Ltail\@

.Ltaildone\@:
        .endm

/* ------------------------------------------------------------------ */
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        testq   %rdi, %rdi
        jle     .Lret                   /* tsteps <= 0: nothing to do         */

        movq    %rdx, %r8               /* r8 = A                             */
        movq    %rcx, %r9               /* r9 = B                             */
        vbroadcastsd .Lthree(%rip), %ymm3

        .p2align 4
.Ltsteps:
        SWEEP   %r8, %r9                /* B from A                           */
        SWEEP   %r9, %r8                /* A from B                           */
        decq    %rdi
        jnz     .Ltsteps

.Lret:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
