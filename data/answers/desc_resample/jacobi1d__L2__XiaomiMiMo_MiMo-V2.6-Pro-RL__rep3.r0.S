/*
 * jacobi1d(long tsteps, long n, double *A, double *B)   [System V AMD64 ABI]
 *
 *   for (t = 0; t < tsteps; ++t) {
 *       for (i = 1; i <= n-2; ++i) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *       for (i = 1; i <= n-2; ++i) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *   }
 *
 * Elements 0 and n-1 of both arrays are never written (only used as
 * neighbouring values).  Requires AVX2 (vbroadcastsd ymm form).
 *
 * Registers during the time loop:
 *   r15 = tsteps counter, r12 = A, r13 = B, r14 = n-2 (interior count)
 *   ymm15 = 3.0 broadcast (used by both vdivpd and vdivsd)
 *
 * The JIT-free helper below never uses "call": it is a macro expanded twice
 * per time step (A->B and B->A), so no other function is ever called.
 */

        .text

/*
 * JACOBI_HALF src, dst
 *   dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0   for i = 1 .. n-2
 *   \src / \dst are register names (without '%').
 *   Clobbers: rax, rbx, rcx, rdx, xmm0/ymm0-2
 */
        .macro  JACOBI_HALF src, dst

        leaq    8(%\src), %rax              /* rax = &src[1]                */
        leaq    8(%\dst), %rbx              /* rbx = &dst[1]                */

        movq    %r14, %rcx
        andq    $-4, %rcx                   /* vectorised count (mult of 4) */
        je      .Lh\@_scal                  /* fewer than 4 points: tail    */

        .p2align 4
.Lh\@_vloop:
        vmovupd -8(%rax), %ymm0             /* src[i-1 .. i+2]              */
        vmovupd   (%rax), %ymm1             /* src[i   .. i+3]              */
        vmovupd  8(%rax), %ymm2             /* src[i+1 .. i+4]              */
        vaddpd  %ymm1, %ymm0, %ymm0         /* (src[i-1]+src[i]) ...        */
        vaddpd  %ymm2, %ymm0, %ymm0         /* ... + src[i+1]  (C order)    */
        vdivpd  %ymm15, %ymm0, %ymm0        /* exact IEEE /3.0              */
        vmovupd %ymm0, (%rbx)               /* dst[i .. i+3], i >= 1        */
        addq    $32, %rax
        addq    $32, %rbx
        subq    $4, %rcx
        jnz     .Lh\@_vloop

.Lh\@_scal:
        movq    %r14, %rdx
        andq    $3, %rdx                    /* remaining count (0..3)       */
        je      .Lh\@_end
.Lh\@_sloop:
        vmovsd  -8(%rax), %xmm0             /* src[i-1]                     */
        vaddsd    (%rax), %xmm0, %xmm0      /* src[i-1] + src[i]            */
        vaddsd   8(%rax), %xmm0, %xmm0      /* ... + src[i+1]               */
        vdivsd  %xmm15, %xmm0, %xmm0        /* exact IEEE /3.0              */
        vmovsd  %xmm0, (%rbx)               /* dst[i]                       */
        addq    $8, %rax
        addq    $8, %rbx
        decq    %rdx
        jnz     .Lh\@_sloop
.Lh\@_end:
        .endm


        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15                  /* tsteps                      */
        movq    %rdx, %r12                  /* A                           */
        movq    %rcx, %r13                  /* B                           */
        leaq    -2(%rsi), %r14              /* interior count = n-2        */

        /* robustness: nothing to do for tsteps <= 0 or n < 3 */
        testq   %r15, %r15
        jle     .Lepilogue
        cmpq    $1, %r14
        jl      .Lepilogue

        vbroadcastsd .Lc3(%rip), %ymm15     /* 3.0 in all four lanes       */

        .p2align 4
.Ltloop:
        JACOBI_HALF r12, r13                /* B[i] from A                 */
        JACOBI_HALF r13, r12                /* A[i] from B                 */
        decq    %r15
        jnz     .Ltloop

.Lepilogue:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi1d, .-jacobi1d


        .section        .rodata
        .align  8
.Lc3:
        .double 3.0

        .section        .note.GNU-stack,"",@progbits
