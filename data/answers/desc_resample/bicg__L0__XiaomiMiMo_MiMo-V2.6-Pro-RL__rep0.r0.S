/*
 * void bicg(long m, long n, const double *A,
 *           double *s, double *q, const double *p, const double *r);
 *
 * System V AMD64:
 *   rdi = m,  rsi = n,  rdx = A,  rcx = s,  r8 = q,  r9 = p,  8(%rsp) = r
 *
 * A is an n x m row-major matrix: element (i, j) is A[i*m + j].
 *
 * Reference code:
 *   for (i = 0; i < m; i++) s[i] = 0.0;
 *   for (i = 0; i < n; i++) {
 *       q[i] = 0.0;
 *       for (j = 0; j < m; j++) {
 *           s[j] += r[i] * A[i*m + j];
 *           q[i] += A[i*m + j] * p[j];
 *       }
 *   }
 *
 * The inner loop is vectorised with 256-bit AVX/AVX2 code (no FMA):
 *   - r[i] is broadcast once per row into ymm15
 *   - 8 doubles per iteration (2 ymm chunks), then 4, then a scalar tail
 *   - q[i] is accumulated in 4 lanes and horizontally summed at the end
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        /* 7th argument (r) lives on the stack; grab it before any push */
        movq    8(%rsp), %r10

        pushq   %rbx
        pushq   %r12
        pushq   %r13

        /* ---------------------------------------------------------------
         *  for (i = 0; i < m; i++) s[i] = 0.0;
         * --------------------------------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rdi, %rax               /* elements left = m          */
        movq    %rcx, %r12               /* write pointer              */
.Lzero_vec:
        cmpq    $4, %rax
        jl      .Lzero_tail
        vmovupd %ymm0, (%r12)
        addq    $32, %r12
        subq    $4, %rax
        jmp     .Lzero_vec
.Lzero_tail:
        testq   %rax, %rax
        je      .Lzero_done
        vmovsd  %xmm0, (%r12)
        addq    $8, %r12
        decq    %rax
        jmp     .Lzero_tail
.Lzero_done:

        /* ---------------------------------------------------------------
         *  outer loop: i = 0 .. n-1
         * --------------------------------------------------------------- */
.Lrow:
        testq   %rsi, %rsi
        je      .Ldone

        vbroadcastsd (%r10), %ymm15      /* ymm15 = r[i] broadcast     */
        vmovsd  (%r10), %xmm13           /* xmm13 = r[i] (scalar)      */
        vxorpd  %ymm14, %ymm14, %ymm14   /* q partial (4 lanes)        */
        vxorpd  %xmm10, %xmm10, %xmm10   /* q partial (scalar tail)    */

        movq    %rdi, %rbx               /* j counter = m              */
        movq    %rcx, %r12               /* &s[j]                      */
        movq    %r9,  %r13               /* &p[j]                      */

        /* --- inner loop: 8 doubles per iteration (2 ymm) --- */
.Lvec8:
        cmpq    $8, %rbx
        jl      .Lvec4

        vmovupd  0(%rdx), %ymm0          /* A[i][j .. j+3]             */
        vmovupd 32(%rdx), %ymm1          /* A[i][j+4 .. j+7]           */
        vmovupd  0(%r12), %ymm2          /* s[j .. j+3]                */
        vmovupd 32(%r12), %ymm3          /* s[j+4 .. j+7]              */
        vmovupd  0(%r13), %ymm4          /* p[j .. j+3]                */
        vmovupd 32(%r13), %ymm5          /* p[j+4 .. j+7]              */

        vmulpd  %ymm0, %ymm15, %ymm6     /* r[i] * A                   */
        vmulpd  %ymm1, %ymm15, %ymm7
        vaddpd  %ymm2, %ymm6, %ymm6      /* s += r[i] * A              */
        vaddpd  %ymm3, %ymm7, %ymm7
        vmovupd %ymm6,  0(%r12)
        vmovupd %ymm7, 32(%r12)

        vmulpd  %ymm4, %ymm0, %ymm6      /* A * p                      */
        vmulpd  %ymm5, %ymm1, %ymm7
        vaddpd  %ymm14, %ymm6, %ymm14    /* q += A * p                 */
        vaddpd  %ymm14, %ymm7, %ymm14

        addq    $64, %rdx
        addq    $64, %r12
        addq    $64, %r13
        subq    $8, %rbx
        jmp     .Lvec8

        /* --- remaining vector chunk: 4 doubles --- */
.Lvec4:
        cmpq    $4, %rbx
        jl      .Ltail

        vmovupd (%rdx), %ymm0
        vmovupd (%r12), %ymm2
        vmovupd (%r13), %ymm4

        vmulpd  %ymm0, %ymm15, %ymm6
        vaddpd  %ymm2, %ymm6, %ymm6
        vmovupd %ymm6, (%r12)

        vmulpd  %ymm4, %ymm0, %ymm6
        vaddpd  %ymm14, %ymm6, %ymm14

        addq    $32, %rdx
        addq    $32, %r12
        addq    $32, %r13
        subq    $4, %rbx

        /* --- scalar tail: 1..3 doubles (or none) --- */
.Ltail:
        testq   %rbx, %rbx
        je      .Lhsum

        vmovsd  (%rdx), %xmm0
        vmovsd  (%r12), %xmm1
        vmovsd  (%r13), %xmm2

        vmulsd  %xmm0, %xmm13, %xmm3     /* r[i] * A[i][j]             */
        vaddsd  %xmm1, %xmm3, %xmm3      /* s[j] += ...                */
        vmovsd  %xmm3, (%r12)

        vmulsd  %xmm2, %xmm0, %xmm3      /* A[i][j] * p[j]             */
        vaddsd  %xmm10, %xmm3, %xmm10    /* q partial += ...           */

        addq    $8, %rdx
        addq    $8, %r12
        addq    $8, %r13
        decq    %rbx
        jmp     .Ltail

        /* --- horizontal sum of the q accumulators -> q[i] --- */
.Lhsum:
        vextractf128 $1, %ymm14, %xmm3   /* high 2 lanes               */
        vaddpd  %xmm14, %xmm3, %xmm3     /* [a0+a2, a1+a3]             */
        vpermilpd $1, %xmm3, %xmm2       /* swap the two doubles       */
        vaddsd  %xmm2, %xmm3, %xmm3      /* scalar sum of 4 lanes      */
        vaddsd  %xmm10, %xmm3, %xmm3     /* plus scalar tail           */
        vmovsd  %xmm3, (%r8)             /* q[i] = ...                 */
        addq    $8, %r8

        addq    $8, %r10                 /* next row of r              */
        decq    %rsi
        jmp     .Lrow

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   bicg, .-bicg
