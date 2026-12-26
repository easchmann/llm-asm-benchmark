/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * Only interior elements (1 .. n-2) of either array are written; the boundary
 * elements 0 and n-1 are never stored to.  The floating point operations are
 * performed in exactly the order of the C code, ((a+b)+c)/3.0, so the results
 * are bit-for-bit identical to the reference implementation.
 *
 * Interior count is m = n-2 (>= 1 since n >= 3).  Each half step is done with
 * 4-wide AVX doubles plus an SSE2/AVX scalar tail of m & 3 points.
 * ymm9/xmm9 hold the broadcast constant 3.0.
 */

        .text

/* D[i] = (S[i-1] + S[i] + S[i+1]) / 3.0   for i = 1 .. m   (uses rbx == m)    */
        .macro  half_step   src, dst
        movq    \src, %rsi              /* &S[0]  == &S[i-1] for i = 1         */
        leaq    8(\dst), %rdx           /* &D[1]  == &D[i]   for i = 1         */
        movq    %rbx, %rcx              /* rcx = m interior points             */
        movq    %rcx, %rax
        shrq    $2, %rax                /* vector iterations of 4 points       */
        je      2f

        .p2align 4
1:
        vmovupd (%rsi), %ymm0           /* S[i-1 .. i+2]                       */
        vmovupd 8(%rsi), %ymm1          /* S[i   .. i+3]                       */
        vmovupd 16(%rsi), %ymm2         /* S[i+1 .. i+4]                       */
        vaddpd  %ymm1, %ymm0, %ymm0     /* (S[i-1] + S[i])                     */
        vaddpd  %ymm2, %ymm0, %ymm0     /* (S[i-1] + S[i]) + S[i+1]            */
        vdivpd  %ymm9, %ymm0, %ymm0     /* / 3.0                               */
        vmovupd %ymm0, (%rdx)           /* D[i .. i+3]                         */
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rax
        jne     1b

2:
        andq    $3, %rcx                /* up to 3 points left                 */
        je      4f

        .p2align 4
3:
        vmovsd  (%rsi), %xmm0
        vaddsd  8(%rsi), %xmm0, %xmm0
        vaddsd  16(%rsi), %xmm0, %xmm0
        vdivsd  %xmm9, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jne     3b
4:
        .endm


        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdi, %r12              /* tsteps                              */
        movq    %rdx, %r13              /* A                                   */
        movq    %rcx, %r14              /* B                                   */
        leaq    -2(%rsi), %rbx          /* m = n-2 interior points             */

        testq   %r12, %r12
        jle     .Ldone

        vbroadcastsd .LC3(%rip), %ymm9  /* 3.0 in every lane                   */

        .p2align 4
.Ltstep:
        half_step %r13, %r14            /* A -> B                              */
        half_step %r14, %r13            /* B -> A                              */
        decq    %r12
        jne     .Ltstep

.Ldone:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi1d, .-jacobi1d


        .section        .rodata
        .p2align 3
.LC3:
        .double 3.0

        .section        .note.GNU-stack,"",@progbits
