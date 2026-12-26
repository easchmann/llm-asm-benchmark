/* =========================================================================
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * x86-64, System V AMD64 ABI:  %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * repeat tsteps times
 *     for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *     for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 *
 * A[0], A[n-1], B[0], B[n-1] are fixed boundary values: they are read but
 * never written.  A and B do not overlap.
 *
 * The interior of every sweep is updated 4 elements at a time with AVX2
 * (unaligned loads/stores, so no alignment requirements are imposed on the
 * arrays).  The 0..3 remaining elements are finished with scalar SIMD code.
 *
 * The results are bit-identical to the C expression: the three addends are
 * evaluated left-to-right ((a+b)+c) and the sum is *divided* by 3.0 rather
 * than multiplied by a rounded 1/3.0 constant.
 * ====================================================================== */

/* -----------------------------------------------------------------------
 * JACOBI_PASS SRC, DST
 *
 *   DST[i] = (SRC[i-1] + SRC[i] + SRC[i+1]) / 3.0   for i = 1 .. n-2
 *
 *   SRC, DST are register names holding the two array bases.
 *
 *   Read-only state used by the macro:
 *       %r8  = n - 1                  (updated indices satisfy i < %r8)
 *       %r10 = (n-2) >> 2             (number of 4-wide vector iterations)
 *       %r11 = 1 + ((n-2) & ~3)       (first index left for the tail)
 *       %ymm3 = [3.0,3.0,3.0,3.0] , %xmm4 = 3.0
 *
 *   Clobbers: %rax, %rdx, %rsi, %rcx, %rdi, %ymm0-2 / %xmm0-2
 * ----------------------------------------------------------------------- */
        .macro  JACOBI_PASS SRC, DST

        /* ---- vector part: 4 interior elements per iteration ---- */
        movq    %r10, %rdi
        testq   %rdi, %rdi
        jz      2f
        movq    \SRC, %rax               /* &src[0] == &src[i-1] for i = 1 */
        leaq    8(\SRC), %rdx            /* &src[1] == &src[i]             */
        leaq    16(\SRC), %rsi           /* &src[2] == &src[i+1]           */
        leaq    8(\DST), %rcx            /* &dst[1] == &dst[i]             */
1:
        vmovupd (%rax), %ymm0            /* src[i-1 .. i+2] */
        vmovupd (%rdx), %ymm1            /* src[i   .. i+3] */
        vmovupd (%rsi), %ymm2            /* src[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0      /* (src[i-1] + src[i])            */
        vaddpd  %ymm2, %ymm0, %ymm0      /* + src[i+1]                     */
        vdivpd  %ymm3, %ymm0, %ymm0      /* / 3.0                          */
        vmovupd %ymm0, (%rcx)            /* dst[i .. i+3]                  */
        addq    $32, %rax
        addq    $32, %rdx
        addq    $32, %rsi
        addq    $32, %rcx
        decq    %rdi
        jnz     1b

        /* ---- scalar tail: remaining 0..3 elements ---- */
2:      movq    %r11, %rdi
        cmpq    %r8, %rdi
        jge     4f
3:
        vmovsd  -8(\SRC, %rdi, 8), %xmm0 /* src[i-1] */
        vmovsd   0(\SRC, %rdi, 8), %xmm1 /* src[i]   */
        vmovsd   8(\SRC, %rdi, 8), %xmm2 /* src[i+1] */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, 0(\DST, %rdi, 8)  /* dst[i]   */
        incq    %rdi
        cmpq    %r8, %rdi
        jl      3b
4:
        .endm

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:

        /* trivial degenerate cases (tsteps >= 1 and n >= 3 are guaranteed) */
        testq   %rdi, %rdi
        jle     .Lret
        cmpq    $3, %rsi
        jl      .Lret

        pushq   %r12
        pushq   %r13
        pushq   %r15

        movq    %rdx, %r12               /* A                   */
        movq    %rcx, %r13               /* B                   */
        movq    %rdi, %r15               /* tsteps counter      */

        /* constants */
        vmovupd .Lthree256(%rip), %ymm3  /* 3.0 x 4             */
        vmovsd  .Lthree256(%rip), %xmm4  /* 3.0                 */

        /* sweep geometry (never changes) */
        leaq    -1(%rsi), %r8            /* index limit: i < n-1       */
        leaq    -2(%rsi), %r9            /* count        = n-2         */
        movq    %r9, %r10
        shrq    $2, %r10                 /* vector iterations = count/4 */
        andq    $-4, %r9                 /* elements done by vectors    */
        leaq    1(%r9), %r11             /* first index of the tail     */

        .p2align 4
.Ltloop:
        JACOBI_PASS %r12, %r13           /* B[]  <-  A[] */
        JACOBI_PASS %r13, %r12           /* A[]  <-  B[] */
        decq    %r15
        jnz     .Ltloop

        vzeroupper
        popq    %r15
        popq    %r13
        popq    %r12
.Lret:
        ret
        .size   jacobi1d, .-jacobi1d

        .section        .rodata
        .p2align 5
.Lthree256:
        .double 3.0, 3.0, 3.0, 3.0

        .section        .note.GNU-stack,"",@progbits
