/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * for (t = 0; t < tsteps; ++t) {
 *     for (i = 1; i < n - 1; ++i)
 *         B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i < n - 1; ++i)
 *         A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 * A[0], A[n-1], B[0], B[n-1] are never written.
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Register allocation:
 *   r8  = tsteps          r9  = n
 *   r10 = A               r11 = B
 *   ymm7 = 3.0 (4 lanes)  xmm6 = 3.0 (scalar)
 *
 * The inner update processes 4 doubles per iteration with AVX:
 * to build dst[i..i+3] we need src[i-1..i+4], i.e. three shifted
 * unaligned loads.  Maximum index read is <= n-1 for every block that
 * is processed, so nothing outside the arrays is ever touched.
 * The leftover (n-2) mod 4 elements are finished with scalar code.
 * The sum is evaluated as ((left + mid) + right) / 3.0, exactly like
 * the C expression, and is divided by 3.0 (not multiplied by 1/3).
 */

/* ------------------------------------------------------------------
 * STENCIL_PASS src, dst
 *   dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0   for 1 <= i <= n-2
 * Requires: r9 = n, ymm7 = 3.0 broadcast, xmm6 = 3.0
 * Clobbers: rax, rcx, rdi, rsi, ymm0/ymm1/ymm2, xmm0
 * ------------------------------------------------------------------ */
        .macro  STENCIL_PASS src, dst
        leaq    -2(%r9), %rax            /* rax = n-2 (# interior elements) */
        leaq    8(\src), %rdi            /* rdi = &src[1]                     */
        leaq    8(\dst), %rsi            /* rsi = &dst[1]                     */
        movq    %rax, %rcx
        shrq    $2, %rcx                 /* rcx = (n-2) / 4  4-wide blocks    */
        testq   %rcx, %rcx
        jz      2f                       /* nothing wide to do               */

        .p2align 4
1:      /* ---- 4-wide vector block -------------------------------- */
        vmovupd -8(%rdi), %ymm0          /* src[i-1 .. i+2]                   */
        vmovupd   (%rdi), %ymm1          /* src[i   .. i+3]                   */
        vmovupd  8(%rdi), %ymm2          /* src[i+1 .. i+4]                   */
        vaddpd  %ymm1, %ymm0, %ymm0      /* (left + mid) per lane             */
        vaddpd  %ymm2, %ymm0, %ymm0      /* ((left + mid) + right)            */
        vdivpd  %ymm7, %ymm0, %ymm0      /* / 3.0                             */
        vmovupd %ymm0, (%rsi)            /* dst[i .. i+3]                     */
        addq    $32, %rdi
        addq    $32, %rsi
        decq    %rcx
        jnz     1b

2:      /* ---- scalar tail: (n-2) % 4 elements -------------------- */
        andq    $3, %rax
        jz      4f
3:
        vmovsd  -8(%rdi), %xmm0
        vaddsd   (%rdi), %xmm0, %xmm0
        vaddsd  8(%rdi), %xmm0, %xmm0
        vdivsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rax
        jnz     3b
4:
        .endm

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        movq    %rdi, %r8                /* r8 = tsteps                       */
        movq    %rsi, %r9                /* r9 = n                            */
        movq    %rdx, %r10               /* r10 = A                           */
        movq    %rcx, %r11               /* r11 = B                           */

        cmpq    $3, %r9
        jl      .Ldone                   /* n < 3: nothing to do (contract: n>=3) */
        testq   %r8, %r8
        jle     .Ldone                   /* tsteps <= 0: nothing to do        */

        vbroadcastsd .Lc3(%rip), %ymm7   /* 3.0 in all four lanes             */
        vmovsd  .Lc3(%rip), %xmm6        /* 3.0 for the scalar tail           */

        .p2align 4
.Louter:
        STENCIL_PASS %r10, %r11          /* B[i] = (A[i-1]+A[i]+A[i+1])/3     */
        STENCIL_PASS %r11, %r10          /* A[i] = (B[i-1]+B[i]+B[i+1])/3     */
        decq    %r8
        jnz     .Louter

.Ldone:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align 8
.Lc3:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
