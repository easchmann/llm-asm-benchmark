/*
 * void gemver(long n, double alpha, double beta,
 *             double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z);
 *
 * SysV AMD64 ABI:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2,
 *   stack (in order): w, x, y, z
 *
 * A is n x n row-major: A[i*n + j].
 * Everything vectorized with AVX (4 doubles / ymm); scalar tails use
 * dedicated scalar accumulators so the vector lanes are never clobbered.
 * No calls are made.
 */

        .text
        .globl  gemver
        .type   gemver, @function
        .p2align 4
gemver:
        /* ---- save callee-saved registers ---- */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* stack arguments after 6 pushes: w@56, x@64, y@72, z@80 */
        movq    56(%rsp), %r12            /* w */
        movq    64(%rsp), %r13            /* x */
        movq    72(%rsp), %r14            /* y */
        movq    80(%rsp), %r15            /* z */

        movq    %rdi, %rbx                /* rbx = n                      */
        leaq    (,%rbx,8), %r11           /* r11 = 8*n  (row stride)      */
        movq    %rbx, %rbp
        andq    $-4, %rbp                 /* rbp = n & ~3  (vector limit) */

        vbroadcastsd %xmm0, %ymm12        /* alpha in all 4 lanes */
        vbroadcastsd %xmm1, %ymm13        /* beta  in all 4 lanes */

/*
 * ------------------------------------------------------------------
 * Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * ------------------------------------------------------------------
 */
        movq    %rsi, %r10                /* r10 = current row of A */
        xorl    %eax, %eax                /* i = 0 */
.Lp1_row:
        vbroadcastsd (%rdx,%rax,8), %ymm4 /* u1[i] */
        vbroadcastsd (%r8,%rax,8), %ymm3  /* u2[i] */

        xorl    %edi, %edi                /* j = 0 */
.Lp1_vec:
        cmpq    %rbp, %rdi
        jae     .Lp1_tail
        vmovupd (%rcx,%rdi,8), %ymm0      /* v1[j..j+3] */
        vmulpd  %ymm4, %ymm0, %ymm0       /* u1[i]*v1[...] */
        vmovupd (%r9,%rdi,8), %ymm1       /* v2[j..j+3] */
        vmulpd  %ymm3, %ymm1, %ymm1       /* u2[i]*v2[...] */
        vaddpd  %ymm1, %ymm0, %ymm0       /* t = u1*v1 + u2*v2 */
        vaddpd  (%r10,%rdi,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r10,%rdi,8)
        addq    $4, %rdi
        jmp     .Lp1_vec

.Lp1_tail:                                /* scalar remainder of the row */
        cmpq    %rbx, %rdi
        jae     .Lp1_rowend
        vmovsd  (%rcx,%rdi,8), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vmovsd  (%r9,%rdi,8), %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  (%r10,%rdi,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r10,%rdi,8)
        addq    $1, %rdi
        jmp     .Lp1_tail

.Lp1_rowend:
        addq    %r11, %r10                /* next row of A */
        addq    $1, %rax
        cmpq    %rbx, %rax
        jb      .Lp1_row

/*
 * ------------------------------------------------------------------
 * Phase 2:  x[i] += beta * sum_j A[j][i]*y[j]
 * Vectorized over 4 consecutive columns i0..i0+3 of every row.
 * ------------------------------------------------------------------
 */
        xorl    %eax, %eax                /* i0 = 0 */
.Lp2_blk:
        leaq    4(%rax), %rdi
        cmpq    %rbx, %rdi
        ja      .Lp2_tail                  /* fewer than 4 columns left */

        leaq    (%rsi,%rax,8), %r10        /* A + i0*8          */
        leaq    (%r13,%rax,8), %r9         /* x + i0*8          */
        vxorpd  %ymm0, %ymm0, %ymm0        /* sum = 0           */
        movq    %r10, %rbp                 /* A cursor          */
        xorl    %edi, %edi                 /* j = 0             */
.Lp2_j:
        vmovupd (%rbp), %ymm1              /* A[j*n + i0 .. +3] */
        vbroadcastsd (%r14,%rdi,8), %ymm2  /* y[j]              */
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    %r11, %rbp
        addq    $1, %rdi
        cmpq    %rbx, %rdi
        jb      .Lp2_j

        vmulpd  %ymm13, %ymm0, %ymm0       /* beta * sum        */
        vaddpd  (%r9), %ymm0, %ymm0        /* x[...] + ...      */
        vmovupd %ymm0, (%r9)
        addq    $4, %rax
        jmp     .Lp2_blk

.Lp2_tail:                                /* scalar columns */
        cmpq    %rbx, %rax
        jae     .Lp3
        leaq    (%rsi,%rax,8), %rbp        /* A + i*8 */
        vxorpd  %xmm0, %xmm0, %xmm0
        xorl    %edi, %edi
.Lp2t_j:
        vmovsd  (%rbp), %xmm1              /* A[j*n + i] */
        vmulsd  (%r14,%rdi,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %r11, %rbp
        addq    $1, %rdi
        cmpq    %rbx, %rdi
        jb      .Lp2t_j
        vmulsd  %xmm13, %xmm0, %xmm0       /* beta * sum */
        vaddsd  (%r13,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rax,8)
        addq    $1, %rax
        jmp     .Lp2_tail

/*
 * ------------------------------------------------------------------
 * Phase 3:  x[i] += z[i]
 * ------------------------------------------------------------------
 */
.Lp3:
        movq    %rbx, %rbp
        andq    $-4, %rbp                  /* recompute vector limit */
        xorl    %eax, %eax
.Lp3_vec:
        cmpq    %rbp, %rax
        jae     .Lp3_tail
        vmovupd (%r13,%rax,8), %ymm0
        vaddpd  (%r15,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lp3_vec
.Lp3_tail:
        cmpq    %rbx, %rax
        jae     .Lp4
        vmovsd  (%r13,%rax,8), %xmm0
        vaddsd  (%r15,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rax,8)
        addq    $1, %rax
        jmp     .Lp3_tail

/*
 * ------------------------------------------------------------------
 * Phase 4:  w[i] += alpha * sum_j A[i][j]*x[j]
 *
 * The scalar remainder of each row is accumulated in %xmm6 (which is
 * cleared per row) instead of touching %ymm0:  vaddsd zeroes the upper
 * lanes of its destination and would destroy the vector accumulators.
 * ------------------------------------------------------------------
 */
.Lp4:
        movq    %rsi, %r10                 /* row cursor over A */
        xorl    %eax, %eax                 /* i = 0 */
.Lp4_row:
        vxorpd  %ymm0, %ymm0, %ymm0        /* 4 vector accumulators */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm6, %xmm6, %xmm6        /* scalar tail accumulator */
        xorl    %edi, %edi                 /* j = 0 */

.Lp4_v16:                                 /* 16 doubles per step */
        leaq    16(%rdi), %r9
        cmpq    %rbx, %r9
        ja      .Lp4_v4

        vmovupd (%r10,%rdi,8), %ymm4
        vmovupd (%r13,%rdi,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%r10,%rdi,8), %ymm4
        vmovupd 32(%r13,%rdi,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%r10,%rdi,8), %ymm4
        vmovupd 64(%r13,%rdi,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%r10,%rdi,8), %ymm4
        vmovupd 96(%r13,%rdi,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $16, %rdi
        jmp     .Lp4_v16

.Lp4_v4:                                  /* 4 doubles per step */
        cmpq    %rbp, %rdi
        jae     .Lp4_scalar
        vmovupd (%r10,%rdi,8), %ymm4
        vmovupd (%r13,%rdi,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %rdi
        jmp     .Lp4_v4

.Lp4_scalar:                              /* scalar remainder -> xmm6 */
        cmpq    %rbx, %rdi
        jae     .Lp4_reduce
        vmovsd  (%r10,%rdi,8), %xmm4
        vmulsd  (%r13,%rdi,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6
        addq    $1, %rdi
        jmp     .Lp4_scalar

.Lp4_reduce:                              /* horizontal sum + tail */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm6, %xmm0, %xmm0        /* add scalar remainder */

        vmulsd  %xmm12, %xmm0, %xmm0      /* alpha * sum          */
        vaddsd  (%r12,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%rax,8)

        addq    %r11, %r10                /* next row of A */
        addq    $1, %rax
        cmpq    %rbx, %rax
        jb      .Lp4_row

        /* ---- epilogue ---- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
