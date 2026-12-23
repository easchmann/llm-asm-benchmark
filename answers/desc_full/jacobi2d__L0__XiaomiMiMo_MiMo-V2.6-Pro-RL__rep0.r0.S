/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:
 *   tsteps = %rdi, n = %rsi, A = %rdx, B = %rcx
 *
 * A and B are n x n matrices, row major, element (i,j) at index i*n + j.
 * Only interior points 1 <= i,j <= n-2 are written; borders stay fixed.
 *
 * Uses SSE2 / AVX (AVX2 allowed) only, no calls, no AVX-512.
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
        .p2align 4
jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15          /* tsteps                        */
        movq    %rsi, %r12          /* n                             */
        movq    %rdx, %r13          /* A  (source of 1st sweep)      */
        movq    %rcx, %r14          /* B  (destination of 1st sweep) */

        /* nothing to do when tsteps < 1 or n < 3 */
        testq   %r15, %r15
        jle     .Ldone
        cmpq    $3, %r12
        jl      .Ldone

        /* row stride in bytes = n*8                                 */
        movq    %r12, %rbx
        shlq    $3, %rbx

        /* vector groups per row = (n-2)/4                           */
        leaq    -2(%r12), %rbp
        shrq    $2, %rbp

        /* constants: 0.2                                            */
        vbroadcastsd .LC0(%rip), %ymm8      /* 4 x 0.2 */
        vmovsd  .LC0(%rip), %xmm9           /* scalar 0.2 */

        /* 2 sweeps per time step: A->B, then B->A                    */
        addq    %r15, %r15                  /* r15 = 2*tsteps        */

        .p2align 4
.Lsweep:
        /* pointers to the first interior row (i = 1)                 */
        leaq    (%r13,%rbx), %r9            /* src row i             */
        leaq    (%r14,%rbx), %r8            /* dst row i             */
        leaq    -2(%r12), %r11              /* rows  = n-2           */

        .p2align 4
.Lrow:
        movq    %r9, %rdx
        subq    %rbx, %rdx                  /* src row i-1           */
        movq    %r9, %rdi
        addq    %rbx, %rdi                  /* src row i+1           */

        movq    $8, %rax                    /* byte offset of column j = 1 */
        movq    %rbp, %rcx
        testq   %rcx, %rcx
        jz      .Ltail

        .p2align 4
.Lvec:
        vmovupd      (%r9,%rax), %ymm0      /* A[i][j .. j+3]        */
        vmovupd    -8(%r9,%rax), %ymm1      /* A[i][j-1 .. j+2]      */
        vmovupd     8(%r9,%rax), %ymm2      /* A[i][j+1 .. j+4]      */
        vaddpd     %ymm1, %ymm0, %ymm0      /* + left                */
        vaddpd     %ymm2, %ymm0, %ymm0      /* + right               */
        vmovupd      (%rdi,%rax), %ymm3     /* A[i+1][j .. j+3]      */
        vmovupd      (%rdx,%rax), %ymm4     /* A[i-1][j .. j+3]      */
        vaddpd     %ymm3, %ymm0, %ymm0      /* + A[i+1]              */
        vaddpd     %ymm4, %ymm0, %ymm0      /* + A[i-1]              */
        vmulpd     %ymm8, %ymm0, %ymm0      /* * 0.2                 */
        vmovupd    %ymm0, (%r8,%rax)        /* store                 */
        addq    $32, %rax
        decq    %rcx
        jnz     .Lvec

.Ltail:
        /* remaining (n-2) % 4 columns, scalar                        */
        leaq    -2(%r12), %rcx
        andq    $3, %rcx
        testq   %rcx, %rcx
        jz      .Lrowdone

        .p2align 4
.Lscalar:
        vmovsd      (%r9,%rax), %xmm0
        vaddsd    -8(%r9,%rax), %xmm0, %xmm0
        vaddsd     8(%r9,%rax), %xmm0, %xmm0
        vaddsd      (%rdi,%rax), %xmm0, %xmm0   /* row i+1           */
        vaddsd      (%rdx,%rax), %xmm0, %xmm0   /* row i-1           */
        vmulsd     %xmm9, %xmm0, %xmm0
        vmovsd     %xmm0, (%r8,%rax)
        addq    $8, %rax
        decq    %rcx
        jnz     .Lscalar

.Lrowdone:
        addq    %rbx, %r9                   /* next source row       */
        addq    %rbx, %r8                   /* next destination row  */
        decq    %r11
        jnz     .Lrow

        /* next sweep: switch roles of A and B                        */
        xchg    %r13, %r14
        decq    %r15
        jnz     .Lsweep

        vzeroupper

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align 8
.LC0:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
