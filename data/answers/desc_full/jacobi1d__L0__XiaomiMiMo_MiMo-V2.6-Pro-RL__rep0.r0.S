asm
/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Semantics (exactly as in C):
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *       for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *   }
 *
 * Implementation notes:
 *   - Interior point count is m = n-2 (>= 1 since n >= 3).
 *   - Each sweep ("half step") walks the interior of the destination array
 *     with AVX 4-wide doubles; m & 3 remaining points are done with SSE2
 *     scalar operations.
 *   - The summation order ((a+b)+c) and the division by exactly 3.0 are kept
 *     identical to the C code, so the results are bit-for-bit the same.
 *   - Loads/stores are unaligned (vmovupd/vmovsd) since the caller's buffers
 *     may be at any alignment.
 *   - Only D[1 .. n-2] is written; D[0] and D[n-1] are never touched.
 */

        .text

/* one sweep:  D[i] = (S[i-1] + S[i] + S[i+1]) / 3.0   for i = 1 .. n-2       */
        .macro  half_step   src, dst
        movq    \src, %rsi              /* ptr to S[0] = S[i-1] for i = 1     */
        leaq    8(\dst), %rdx           /* ptr to D[1] = D[i]   for i = 1     */
        movq    %rbx, %rcx              /* cnt = n-2 interior points          */
        movq    %rcx, %rax
        shrq    $2, %rax                /* number of 4-wide vector iterations */
        je      .Ltail\@

        .p2align 4
.Lvec\@:
        vmovupd (%rsi), %ymm0           /* S[i-1 .. i+2]                      */
        vmovupd 8(%rsi), %ymm1          /* S[i   .. i+3]                      */
        vmovupd 16(%rsi), %ymm2         /* S[i+1 .. i+4]                      */
        vaddpd  %ymm1, %ymm0, %ymm0     /* (S[i-1] + S[i]) + ..               */
        vaddpd  %ymm2, %ymm0, %ymm0     /* ((S[i-1] + S[i]) + S[i+1])         */
        vdivpd  .LC3(%rip), %ymm0, %ymm0/* / 3.0  (4 lanes)                   */
        vmovupd %ymm0, (%rdx)           /* D[i .. i+3]                        */
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rax
        jne     .Lvec\@

.Ltail\@:
        andq    $3, %rcx                /* 0 .. 3 points left                 */
        je      .Lstop\@
        .p2align 4
.Lsc\@:
        vmovsd  (%rsi), %xmm0           /* S[i-1]                             */
        vaddsd  8(%rsi), %xmm0, %xmm0   /* S[i-1] + S[i]                      */
        vaddsd  16(%rsi), %xmm0, %xmm0  /* (S[i-1] + S[i]) + S[i+1]           */
        vdivsd  .LC3(%rip), %xmm0, %xmm0/* / 3.0                              */
        vmovsd  %xmm0, (%rdx)           /* D[i]                               */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jne     .Lsc\@

.Lstop\@:
        .endm


        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* tsteps                     */
        movq    %rsi, %r13              /* n                          */
        movq    %rdx, %r14              /* A                          */
        movq    %rcx, %r15              /* B                          */
        leaq    -2(%r13), %rbx          /* interior count  n-2        */

        testq   %r12, %r12
        jle     .Ldone

        .p2align 4
.Ltstep:
        half_step %r14, %r15            /* A -> B                     */
        half_step %r15, %r14            /* B -> A                     */
        decq    %r12
        jne     .Ltstep

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi1d, .-jacobi1d


        .section        .rodata
        .align  32
.LC3:
        .double 3.0, 3.0, 3.0, 3.0

        .section        .note.GNU-stack,"",@progbits
