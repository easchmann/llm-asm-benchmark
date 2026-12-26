/* gemver  --  x86-64 (System V ABI), GNU assembler (AT&T syntax)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z);
 *
 * A is an n x n matrix, row-major: A[i*n + j].
 *
 * Usage: gcc -c gemver.S   (or assemble with gas directly)
 * Only AVX/AVX2 FP-double instructions are used (no AVX-512), no FMA so the
 * rounding behaviour stays close to the reference double arithmetic, and no
 * library routines are called.
 */

        .text
        .p2align 4
        .globl  gemver
        .type   gemver, @function
gemver:
        /* ---- save callee-saved registers, keep stack 16-byte aligned ---- */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                /* rsp % 16 == 0                   */

        /* incoming:
         *   rdi = n,  xmm0 = alpha, xmm1 = beta
         *   rsi = A,  rdx = u1, rcx = v1, r8 = u2, r9 = v2
         * after the prologue (6 pushes + 8 bytes):
         *   64(%rsp) = w, 72(%rsp) = x, 80(%rsp) = y, 88(%rsp) = z
         */
        movq    %rdi, %r12              /* r12 = n                         */
        movq    %rsi, %r13              /* r13 = A                         */
        movq    %rdx, %r14              /* r14 = u1                        */
        movq    %r8,  %r15              /* r15 = u2                        */
        movq    %rcx, %rdi              /* rdi = v1 (base)                 */
        movq    %r9,  %rsi              /* rsi = v2 (base)                 */

        vbroadcastsd %xmm0, %ymm15      /* ymm15 = alpha, alpha, ...       */
        vbroadcastsd %xmm1, %ymm14      /* ymm14 = beta,  beta,  ...       */

        testq   %r12, %r12
        jle     .Ldone

        /* ==============================================================
         * Phase 1:  A[i*n+j] = A[i*n+j] + u1[i]*v1[j] + u2[i]*v2[j]
         *   (i outer, j inner, row-wise -> contiguous accesses)
         * ============================================================== */
        xorq    %rbx, %rbx              /* i = 0                           */
        movq    %r13, %rax              /* rax = &A[i*n] (auto-advances)   */
.Lrow1:
        vbroadcastsd (%r14,%rbx,8), %ymm2   /* ymm2 = u1[i] x 4           */
        vbroadcastsd (%r15,%rbx,8), %ymm3   /* ymm3 = u2[i] x 4           */

        movq    %rdi, %r10              /* v1 pointer                      */
        movq    %rsi, %r11              /* v2 pointer                      */

        movq    %r12, %rcx
        shrq    $2, %rcx                /* n / 4                           */
        je      .Ltail1
.Lvec1:
        vmovupd (%r10), %ymm0           /* v1[j..j+3]                      */
        vmulpd  %ymm2, %ymm0, %ymm0     /* u1[i] * v1                      */
        vmovupd (%rax), %ymm1           /* A[i][j..j+3]                    */
        vaddpd  %ymm0, %ymm1, %ymm1     /* A + u1v1                        */
        vmovupd (%r11), %ymm0           /* v2[j..j+3]                      */
        vmulpd  %ymm3, %ymm0, %ymm0     /* u2[i] * v2                      */
        vaddpd  %ymm0, %ymm1, %ymm1     /* (A + u1v1) + u2v2               */
        vmovupd %ymm1, (%rax)

        addq    $32, %r10
        addq    $32, %r11
        addq    $32, %rax
        decq    %rcx
        jne     .Lvec1
.Ltail1:
        movq    %r12, %rcx
        andq    $3, %rcx                /* n & 3                           */
        je      .Lnext1
.Ltloop1:
        vmovsd  (%r10), %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0     /* u1[i]*v1[j]                     */
        vmovsd  (%rax), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1     /* A + u1v1                        */
        vmovsd  (%r11), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0     /* u2[i]*v2[j]                     */
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)

        addq    $8, %r10
        addq    $8, %r11
        addq    $8, %rax
        decq    %rcx
        jne     .Ltloop1
.Lnext1:
        incq    %rbx
        cmpq    %r12, %rbx
        jl      .Lrow1

        /* ==============================================================
         * Phase 2:  x[i] = x[i] + beta * A[j*n+i] * y[j]
         *  (j outer / i inner; each x[i] is still updated in increasing j,
         *   while A is now traversed row-wise and x is kept in registers)
         * ============================================================== */
        movq    64(%rsp), %rbx          /* rbx = w (for phase 4)           */
        movq    72(%rsp), %r14          /* r14 = x                         */
        movq    80(%rsp), %r15          /* r15 = y                         */

        movq    %r13, %rax              /* rax = &A[j*n]                   */
        xorq    %rcx, %rcx              /* j = 0                           */
.Lrow2:
        vbroadcastsd (%r15,%rcx,8), %ymm2   /* ymm2 = y[j] x 4            */

        movq    %r14, %r10              /* x pointer                       */
        movq    %r12, %rdx
        shrq    $2, %rdx
        je      .Ltail2
.Lvec2:
        vmovupd (%rax), %ymm0           /* A[j*n+i..]                      */
        vmulpd  %ymm14, %ymm0, %ymm0    /* * beta                          */
        vmulpd  %ymm2, %ymm0, %ymm0     /* * y[j]                          */
        vaddpd  (%r10), %ymm0, %ymm0    /* + x[i]                          */
        vmovupd %ymm0, (%r10)

        addq    $32, %rax
        addq    $32, %r10
        decq    %rdx
        jne     .Lvec2
.Ltail2:
        movq    %r12, %rdx
        andq    $3, %rdx
        je      .Lnext2
.Ltloop2:
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0    /* * beta                          */
        vmulsd  %xmm2, %xmm0, %xmm0     /* * y[j]                          */
        vaddsd  (%r10), %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)

        addq    $8, %rax
        addq    $8, %r10
        decq    %rdx
        jne     .Ltloop2
.Lnext2:
        incq    %rcx
        cmpq    %r12, %rcx
        jl      .Lrow2

        /* ==============================================================
         * Phase 3:  x[i] = x[i] + z[i]
         * ============================================================== */
        movq    88(%rsp), %rdi          /* z                               */
        movq    %r14, %rax              /* x pointer                       */
        movq    %r12, %rdx
        shrq    $2, %rdx
        je      .Ltail3
.Lvec3:
        vmovupd (%rax), %ymm0
        vaddpd  (%rdi), %ymm0, %ymm0
        vmovupd %ymm0, (%rax)

        addq    $32, %rax
        addq    $32, %rdi
        decq    %rdx
        jne     .Lvec3
.Ltail3:
        movq    %r12, %rdx
        andq    $3, %rdx
        je      .Lphase4
.Ltloop3:
        vmovsd  (%rax), %xmm0
        vaddsd  (%rdi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)

        addq    $8, %rax
        addq    $8, %rdi
        decq    %rdx
        jne     .Ltloop3

        /* ==============================================================
         * Phase 4:  w[i] = w[i] + alpha * A[i*n+j] * x[j]
         *   Row-wise A access, 16 j-elements per main iteration
         *   (4 accumulators), a 4-wide strip loop and a scalar tail.
         * ============================================================== */
.Lphase4:
        movq    %r13, %rax              /* rax = &A[i*n]                   */
        xorq    %rcx, %rcx              /* i = 0                           */
.Lrow4:
        vxorpd  %ymm0, %ymm0, %ymm0     /* 4 lane-groups of partial sums   */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4     /* 4-wide remainder chunks         */
        vxorpd  %ymm5, %ymm5, %ymm5     /* scalar tail (lane 0)            */

        movq    %r14, %r11              /* x pointer                       */
        movq    %r12, %rdx              /* n                               */

        movq    %rdx, %r8
        shrq    $4, %r8                 /* n / 16                          */
        je      .Lrest4
.Lvec4:
        vmovupd (%rax), %ymm6
        vmulpd  %ymm15, %ymm6, %ymm6    /* * alpha                         */
        vmulpd  (%r11), %ymm6, %ymm6    /* * x[j..j+3]                     */
        vaddpd  %ymm6, %ymm0, %ymm0

        vmovupd 32(%rax), %ymm6
        vmulpd  %ymm15, %ymm6, %ymm6
        vmulpd  32(%r11), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1

        vmovupd 64(%rax), %ymm6
        vmulpd  %ymm15, %ymm6, %ymm6
        vmulpd  64(%r11), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2

        vmovupd 96(%rax), %ymm6
        vmulpd  %ymm15, %ymm6, %ymm6
        vmulpd  96(%r11), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3

        addq    $128, %rax
        addq    $128, %r11
        decq    %r8
        jne     .Lvec4
.Lrest4:
        movq    %rdx, %r8
        andq    $15, %r8                /* (n & 15) / 4  4-wide chunks     */
        shrq    $2, %r8
        je      .Lsrest4
.Lvec4r:
        vmovupd (%rax), %ymm6
        vmulpd  %ymm15, %ymm6, %ymm6
        vmulpd  (%r11), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4

        addq    $32, %rax
        addq    $32, %r11
        decq    %r8
        jne     .Lvec4r
.Lsrest4:
        movq    %rdx, %r8
        andq    $3, %r8                 /* n & 3                           */
        je      .Lreduce4
.Lscal4:
        vmovsd  (%rax), %xmm6
        vmulsd  %xmm15, %xmm6, %xmm6    /* * alpha                         */
        vmulsd  (%r11), %xmm6, %xmm6    /* * x[j]                          */
        vaddsd  %xmm6, %xmm5, %xmm5

        addq    $8, %rax
        addq    $8, %r11
        decq    %r8
        jne     .Lscal4
.Lreduce4:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm1  /* horizontal sum of the 4 lanes   */
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        vaddsd  %xmm5, %xmm0, %xmm0     /* scalar tail part                */
        vaddsd  (%rbx,%rcx,8), %xmm0, %xmm0    /* + w[i]                   */
        vmovsd  %xmm0, (%rbx,%rcx,8)

        incq    %rcx
        cmpq    %r12, %rcx
        jl      .Lrow4

        /* ------------------- epilogue ------------------- */
.Ldone:
        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        retq

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
