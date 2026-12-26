/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * For every time step two sweeps are performed:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
 *
 * The interior of every sweep is vectorised with AVX2 (4 doubles per
 * iteration); a scalar tail of at most 3 elements finishes the sweep.
 * Read and write memory traffic is always confined to indices ... of the
 * respective arrays: no vector load/store ever goes beyond A[n-1]/B[n-1].
 *
 * The division by exactly 3.0 is kept as a divide (not a reciprocal
 * multiply) so that the results are bit-identical to the C reference.
 */

        .text

        /*
         * SWEEP DST, SRC
         *   reproduces:  for (i = 1; i < n-1; i++)
         *                  DST[i] = (SRC[i-1] + SRC[i] + SRC[i+1]) / 3.0;
         *
         * Inputs (set once before the time loop):
         *   r8 = n-2   number of elements written
         *   r9 = (n-2) & ~3   elements handled by the vectorised loop
         *   ymm3 = 3.0 broadcast to all four lanes
         * Scratch: rax, rsi, r11, xmm0/ymm0..ymm2
         */
        .macro  SWEEP DST, SRC

        movq    \SRC, %r11              /* r11 -> SRC[i-1]                */
        leaq    8(\DST), %rax           /* rax -> DST[i]                  */
        movq    %r9, %rsi               /* vectorised element count       */
        testq   %rsi, %rsi
        jz      2f                      /* nothing vectorised             */
1:      /* vector loop: 4 elements, loads up to SRC[i+4] which is <= SRC[n-1] */
        vmovupd (%r11), %ymm0           /* SRC[i-1..i+2]                  */
        vmovupd 8(%r11), %ymm1          /* SRC[i  ..i+3]                  */
        vmovupd 16(%r11), %ymm2         /* SRC[i+1..i+4]                  */
        vaddpd  %ymm1, %ymm0, %ymm0     /* SRC[i-1] + SRC[i]              */
        vaddpd  %ymm2, %ymm0, %ymm0     /*         + SRC[i+1]             */
        vdivpd  %ymm3, %ymm0, %ymm0     /* / 3.0                          */
        vmovupd %ymm0, (%rax)           /* DST[i..i+3]                    */
        addq    $32, %rax
        addq    $32, %r11
        subq    $4, %rsi
        jnz     1b
2:      /* scalar tail: (n-2) % 3 elements                                */
        movq    %r8, %rsi
        andq    $3, %rsi
        jz      4f
3:      movsd   (%r11), %xmm0           /* SRC[i-1]                       */
        addsd   8(%r11), %xmm0          /* SRC[i-1] + SRC[i]              */
        addsd   16(%r11), %xmm0         /*         + SRC[i+1]             */
        divsd   %xmm3, %xmm0            /* / 3.0                          */
        movsd   %xmm0, (%rax)
        addq    $8, %rax
        addq    $8, %r11
        decq    %rsi
        jnz     3b
4:
        .endm

        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        .cfi_startproc

        cmpq    $3, %rsi                /* n >= 3 is guaranteed, be safe  */
        jb      .Ldone
        testq   %rdi, %rdi              /* tsteps > 0                     */
        jle     .Ldone

        vbroadcastsd .Lthree(%rip), %ymm3

        movq    %rsi, %r8
        subq    $2, %r8                 /* r8 = n-2                       */
        movq    %r8, %r9
        andq    $-4, %r9                /* r9 = (n-2) & ~3                */

.Ltloop:
        SWEEP   %rcx, %rdx              /* B = stencil(A)                 */
        SWEEP   %rdx, %rcx              /* A = stencil(B)                 */
        decq    %rdi
        jnz     .Ltloop

.Ldone:
        vzeroupper
        ret
        .cfi_endproc
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  16
.Lthree:
        .double 3.0
        .double 3.0
        .double 3.0
        .double 3.0
