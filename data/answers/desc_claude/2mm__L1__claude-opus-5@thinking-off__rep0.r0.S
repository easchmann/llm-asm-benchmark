/* mm2: tmp = alpha*A*B ; D = beta*D + tmp*C
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * Registers on entry (SysV):
 *   rdi = ni
 *   rsi = nj
 *   rdx = nk
 *   rcx = nl
 *   xmm0 = alpha
 *   xmm1 = beta
 *   r8  = tmp
 *   r9  = A
 *   [rsp+8]  = B
 *   [rsp+16] = C
 *   [rsp+24] = D
 */

        .text
        .globl  mm2
        .type   mm2, @function

mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $136, %rsp

        /* stack frame layout (relative to %rsp):
         *   0   : ni
         *   8   : nj
         *   16  : nk
         *   24  : nl
         *   32  : tmp
         *   40  : A
         *   48  : B
         *   56  : C
         *   64  : D
         *   72  : alpha (double)
         *   80  : beta  (double)
         *   88  : scratch: current row pointer
         *   96  : scratch: loop bound
         *   104 : scratch
         *   112 : scratch
         *   120 : scratch
         */

        movq    %rdi, 0(%rsp)           /* ni  */
        movq    %rsi, 8(%rsp)           /* nj  */
        movq    %rdx, 16(%rsp)          /* nk  */
        movq    %rcx, 24(%rsp)          /* nl  */
        movq    %r8,  32(%rsp)          /* tmp */
        movq    %r9,  40(%rsp)          /* A   */
        movq    16(%rbp), %rax          /* B   */
        movq    %rax, 48(%rsp)
        movq    24(%rbp), %rax          /* C   */
        movq    %rax, 56(%rsp)
        movq    32(%rbp), %rax          /* D   */
        movq    %rax, 64(%rsp)
        vmovsd  %xmm0, 72(%rsp)         /* alpha */
        vmovsd  %xmm1, 80(%rsp)         /* beta  */

        vzeroupper

/* ===================================================================
 * PHASE 1:  tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
 *
 * Loop order i, k, j  so that the inner j loop walks contiguous
 * memory in both B (row k) and tmp (row i).
 *
 * We first zero row i of tmp, then accumulate, then scale by alpha.
 * ===================================================================
 */

        movq    0(%rsp), %rax           /* ni */
        testq   %rax, %rax
        jle     .Lphase2
        movq    8(%rsp), %rax           /* nj */
        testq   %rax, %rax
        jle     .Lphase2

        xorq    %r12, %r12              /* i = 0 */

        /* r13 = &A[i][0], r14 = &tmp[i][0] */
        movq    40(%rsp), %r13          /* A */
        movq    32(%rsp), %r14          /* tmp */

.Lp1_i:
        /* ---- zero tmp row i (nj doubles) ---- */
        movq    8(%rsp), %rcx           /* nj */
        movq    %r14, %rdi
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rcx, %rax
        andq    $-4, %rax               /* nj4 = nj & ~3 */
        xorq    %rdx, %rdx
        testq   %rax, %rax
        jle     .Lp1_zero_tail
.Lp1_zero_v:
        vmovupd %ymm0, (%rdi,%rdx,8)
        addq    $4, %rdx
        cmpq    %rax, %rdx
        jl      .Lp1_zero_v
.Lp1_zero_tail:
        cmpq    %rcx, %rdx
        jge     .Lp1_zero_done
.Lp1_zero_s:
        vmovsd  %xmm0, (%rdi,%rdx,8)
        addq    $1, %rdx
        cmpq    %rcx, %rdx
        jl      .Lp1_zero_s
.Lp1_zero_done:

        /* ---- k loop ---- */
        movq    16(%rsp), %r15          /* nk */
        testq   %r15, %r15
        jle     .Lp1_scale

        movq    48(%rsp), %rbx          /* rbx = &B[0][0] = &B[k][0] for k=0 */
        xorq    %r10, %r10              /* k = 0 */

.Lp1_k:
        /* broadcast a = A[i][k] */
        vbroadcastsd (%r13,%r10,8), %ymm1

        /* skip if zero?  not required; just compute */

        movq    8(%rsp), %rcx           /* nj */
        movq    %rcx, %rax
        andq    $-16, %rax              /* nj16 */
        xorq    %rdx, %rdx

        testq   %rax, %rax
        jle     .Lp1_j8

.Lp1_j16:
        vmovupd 0(%rbx,%rdx,8), %ymm2
        vmovupd 32(%rbx,%rdx,8), %ymm3
        vmovupd 64(%rbx,%rdx,8), %ymm4
        vmovupd 96(%rbx,%rdx,8), %ymm5
        vmulpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vmulpd  %ymm1, %ymm4, %ymm4
        vmulpd  %ymm1, %ymm5, %ymm5
        vmovupd 0(%r14,%rdx,8), %ymm6
        vmovupd 32(%r14,%rdx,8), %ymm7
        vmovupd 64(%r14,%rdx,8), %ymm8
        vmovupd 96(%r14,%rdx,8), %ymm9
        vaddpd  %ymm2, %ymm6, %ymm6
        vaddpd  %ymm3, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm8, %ymm8
        vaddpd  %ymm5, %ymm9, %ymm9
        vmovupd %ymm6, 0(%r14,%rdx,8)
        vmovupd %ymm7, 32(%r14,%rdx,8)
        vmovupd %ymm8, 64(%r14,%rdx,8)
        vmovupd %ymm9, 96(%r14,%rdx,8)
        addq    $16, %rdx
        cmpq    %rax, %rdx
        jl      .Lp1_j16

.Lp1_j8:
        movq    %rcx, %rax
        andq    $-4, %rax               /* nj4 */
        cmpq    %rax, %rdx
        jge     .Lp1_jtail
.Lp1_j4:
        vmovupd 0(%rbx,%rdx,8), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd 0(%r14,%rdx,8), %ymm6
        vaddpd  %ymm2, %ymm6, %ymm6
        vmovupd %ymm6, 0(%r14,%rdx,8)
        addq    $4, %rdx
        cmpq    %rax, %rdx
        jl      .Lp1_j4

.Lp1_jtail:
        cmpq    %rcx, %rdx
        jge     .Lp1_jdone
.Lp1_js:
        vmovsd  0(%rbx,%rdx,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  0(%r14,%rdx,8), %xmm6
        vaddsd  %xmm2, %xmm6, %xmm6
        vmovsd  %xmm6, 0(%r14,%rdx,8)
        addq    $1, %rdx
        cmpq    %rcx, %rdx
        jl      .Lp1_js
.Lp1_jdone:

        /* advance B row pointer by nj doubles */
        leaq    (%rbx,%rcx,8), %rbx
        addq    $1, %r10
        cmpq    %r15, %r10
        jl      .Lp1_k

.Lp1_scale:
        /* tmp[i][*] *= alpha */
        vbroadcastsd 72(%rsp), %ymm1
        movq    8(%rsp), %rcx           /* nj */
        movq    %rcx, %rax
        andq    $-4, %rax
        xorq    %rdx, %rdx
        testq   %rax, %rax
        jle     .Lp1_sc_tail
.Lp1_sc_v:
        vmovupd (%r14,%rdx,8), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r14,%rdx,8)
        addq    $4, %rdx
        cmpq    %rax, %rdx
        jl      .Lp1_sc_v
.Lp1_sc_tail:
        cmpq    %rcx, %rdx
        jge     .Lp1_sc_done
.Lp1_sc_s:
        vmovsd  (%r14,%rdx,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r14,%rdx,8)
        addq    $1, %rdx
        cmpq    %rcx, %rdx
        jl      .Lp1_sc_s
.Lp1_sc_done:

        /* advance A row by nk, tmp row by nj */
        movq    16(%rsp), %rax          /* nk */
        leaq    (%r13,%rax,8), %r13
        movq    8(%rsp), %rax           /* nj */
        leaq    (%r14,%rax,8), %r14

        addq    $1, %r12
        cmpq    0(%rsp), %r12
        jl      .Lp1_i

/* ===================================================================
 * PHASE 2:  D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
 *
 * Loop order i, k, j.  First scale D row i by beta, then accumulate.
 * ===================================================================
 */
.Lphase2:
        movq    0(%rsp), %rax           /* ni */
        testq   %rax, %rax
        jle     .Ldone
        movq    24(%rsp), %rax          /* nl */
        testq   %rax, %rax
        jle     .Ldone

        xorq    %r12, %r12              /* i = 0 */
        movq    32(%rsp), %r13          /* r13 = &tmp[i][0] */
        movq    64(%rsp), %r14          /* r14 = &D[i][0]   */

.Lp2_i:
        /* ---- D row i *= beta ---- */
        vbroadcastsd 80(%rsp), %ymm1
        movq    24(%rsp), %rcx          /* nl */
        movq    %rcx, %rax
        andq    $-4, %rax
        xorq    %rdx, %rdx
        testq   %rax, %rax
        jle     .Lp2_b_tail
.Lp2_b_v:
        vmovupd (%r14,%rdx,8), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r14,%rdx,8)
        addq    $4, %rdx
        cmpq    %rax, %rdx
        jl      .Lp2_b_v
.Lp2_b_tail:
        cmpq    %rcx, %rdx
        jge     .Lp2_b_done
.Lp2_b_s:
        vmovsd  (%r14,%rdx,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r14,%rdx,8)
        addq    $1, %rdx
        cmpq    %rcx, %rdx
        jl      .Lp2_b_s
.Lp2_b_done:

        /* ---- k loop over nj ---- */
        movq    8(%rsp), %r15           /* nj  (inner dim of tmp*C) */
        testq   %r15, %r15
        jle     .Lp2_next

        movq    56(%rsp), %rbx          /* rbx = &C[k][0], k=0 */
        xorq    %r10, %r10              /* k = 0 */

.Lp2_k:
        vbroadcastsd (%r13,%r10,8), %ymm1   /* t = tmp[i][k] */

        movq    24(%rsp), %rcx          /* nl */
        movq    %rcx, %rax
        andq    $-16, %rax
        xorq    %rdx, %rdx
        testq   %rax, %rax
        jle     .Lp2_j4c

.Lp2_j16:
        vmovupd 0(%rbx,%rdx,8), %ymm2
        vmovupd 32(%rbx,%rdx,8), %ymm3
        vmovupd 64(%rbx,%rdx,8), %ymm4
        vmovupd 96(%rbx,%rdx,8), %ymm5
        vmulpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vmulpd  %ymm1, %ymm4, %ymm4
        vmulpd  %ymm1, %ymm5, %ymm5
        vmovupd 0(%r14,%rdx,8), %ymm6
        vmovupd 32(%r14,%rdx,8), %ymm7
        vmovupd 64(%r14,%rdx,8), %ymm8
        vmovupd 96(%r14,%rdx,8), %ymm9
        vaddpd  %ymm2, %ymm6, %ymm6
        vaddpd  %ymm3, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm8, %ymm8
        vaddpd  %ymm5, %ymm9, %ymm9
        vmovupd %ymm6, 0(%r14,%rdx,8)
        vmovupd %ymm7, 32(%r14,%rdx,8)
        vmovupd %ymm8, 64(%r14,%rdx,8)
        vmovupd %ymm9, 96(%r14,%rdx,8)
        addq    $16, %rdx
        cmpq    %rax, %rdx
        jl      .Lp2_j16

.Lp2_j4c:
        movq    %rcx, %rax
        andq    $-4, %rax
        cmpq    %rax, %rdx
        jge     .Lp2_jtail
.Lp2_j4:
        vmovupd 0(%rbx,%rdx,8), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd 0(%r14,%rdx,8), %ymm6
        vaddpd  %ymm2, %ymm6, %ymm6
        vmovupd %ymm6, 0(%r14,%rdx,8)
        addq    $4, %rdx
        cmpq    %rax, %rdx
        jl      .Lp2_j4

.Lp2_jtail:
        cmpq    %rcx, %rdx
        jge     .Lp2_jdone
.Lp2_js:
        vmovsd  0(%rbx,%rdx,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  0(%r14,%rdx,8), %xmm6
        vaddsd  %xmm2, %xmm6, %xmm6
        vmovsd  %xmm6, 0(%r14,%rdx,8)
        addq    $1, %rdx
        cmpq    %rcx, %rdx
        jl      .Lp2_js
.Lp2_jdone:

        /* advance C row pointer by nl doubles */
        leaq    (%rbx,%rcx,8), %rbx
        addq    $1, %r10
        cmpq    %r15, %r10
        jl      .Lp2_k

.Lp2_next:
        /* advance tmp row by nj, D row by nl */
        movq    8(%rsp), %rax           /* nj */
        leaq    (%r13,%rax,8), %r13
        movq    24(%rsp), %rax          /* nl */
        leaq    (%r14,%rax,8), %r14

        addq    $1, %r12
        cmpq    0(%rsp), %r12
        jl      .Lp2_i

.Ldone:
        vzeroupper
        addq    $136, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section        .note.GNU-stack,"",@progbits
