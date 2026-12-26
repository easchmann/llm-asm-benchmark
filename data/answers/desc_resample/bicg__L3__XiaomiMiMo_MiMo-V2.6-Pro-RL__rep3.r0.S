#
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r);
#
#   A : n x m matrix, row major, A[i*m + j]
#   s : output, m elements   ->  s[j] = sum_i A[i][j] * r[i]
#   q : output, n elements   ->  q[i] = sum_j A[i][j] * p[j]
#
# System V AMD64 ABI:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
#
# Strategy: one pass over the rows of A.  For every row
#   * the whole row is folded into s (s += row * r[i])   [vectorised over j]
#   * the dot product with p is accumulated into 4 vector accumulators
# A is therefore read exactly once and both outputs are produced in one
# sweep, which keeps the row in cache for both computations.
#
# Only AVX (128/256-bit) instructions are used; no calls, no stack frame.
#

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:

        movq    8(%rsp), %r10           /* r10 = r (running pointer)   */

        # ------------------------------------------------------------------
        # s is an accumulator: set s[0..m-1] to 0.0
        # ------------------------------------------------------------------
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rcx, %r11              /* running pointer             */
        movq    %rdi, %rax              /* elements left               */
        cmpq    $4, %rax
        jb      .Lzero_tail
        .p2align 4
.Lzero_vec:
        vmovupd %ymm0, (%r11)
        addq    $32, %r11
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lzero_vec
.Lzero_tail:
        testq   %rax, %rax
        jz      .Lrows_init
.Lzero_scalar:
        movq    $0, (%r11)              /* +0.0 */
        addq    $8, %r11
        decq    %rax
        jnz     .Lzero_scalar

        # ------------------------------------------------------------------
        # main loop: iterate over the rows i = 0 .. n-1
        # ------------------------------------------------------------------
.Lrows_init:
        testq   %rsi, %rsi
        jz      .Ldone

        .p2align 4
.Lrow:
        vbroadcastsd (%r10), %ymm4      /* ymm4 = r[i] in every lane   */

        vxorpd  %ymm6, %ymm6, %ymm6     /* 4 independent dot accumulators */
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9
        vxorpd  %xmm10, %xmm10, %xmm10  /* scalar remainder accumulator  */

        xorl    %eax, %eax              /* j = 0 (index)               */

        # ---------------- 16 columns per iteration ------------------------
        movq    %rdi, %r11
        andq    $-16, %r11              /* r11 = m & ~15               */
        cmpq    %r11, %rax
        jae     .Lrest
        .p2align 4
.Lbig:
        # ---- columns j .. j+3 ----
        vmovupd (%rdx,%rax,8), %ymm5            /* a = A[i][j..j+3]    */
        vmulpd  %ymm4, %ymm5, %ymm1             /* t = a * r[i]        */
        vaddpd  (%rcx,%rax,8), %ymm1, %ymm0     /* s += t              */
        vmovupd %ymm0, (%rcx,%rax,8)
        vmulpd  (%r9,%rax,8), %ymm5, %ymm3      /* a * p[j..j+3]       */
        vaddpd  %ymm3, %ymm6, %ymm6

        # ---- columns j+4 .. j+7 ----
        vmovupd 32(%rdx,%rax,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm1
        vaddpd  32(%rcx,%rax,8), %ymm1, %ymm0
        vmovupd %ymm0, 32(%rcx,%rax,8)
        vmulpd  32(%r9,%rax,8), %ymm5, %ymm3
        vaddpd  %ymm3, %ymm7, %ymm7

        # ---- columns j+8 .. j+11 ----
        vmovupd 64(%rdx,%rax,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm1
        vaddpd  64(%rcx,%rax,8), %ymm1, %ymm0
        vmovupd %ymm0, 64(%rcx,%rax,8)
        vmulpd  64(%r9,%rax,8), %ymm5, %ymm3
        vaddpd  %ymm3, %ymm8, %ymm8

        # ---- columns j+12 .. j+15 ----
        vmovupd 96(%rdx,%rax,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm1
        vaddpd  96(%rcx,%rax,8), %ymm1, %ymm0
        vmovupd %ymm0, 96(%rcx,%rax,8)
        vmulpd  96(%r9,%rax,8), %ymm5, %ymm3
        vaddpd  %ymm3, %ymm9, %ymm9

        addq    $16, %rax
        cmpq    %r11, %rax
        jb      .Lbig

        # ---------------- 4 columns per iteration ------------------------
.Lrest:
        movq    %rdi, %r11
        andq    $-4, %r11               /* r11 = m & ~3                */
        cmpq    %r11, %rax
        jae     .Lscalar
        .p2align 4
.Lfour:
        vmovupd (%rdx,%rax,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm1
        vaddpd  (%rcx,%rax,8), %ymm1, %ymm0
        vmovupd %ymm0, (%rcx,%rax,8)
        vmulpd  (%r9,%rax,8), %ymm5, %ymm3
        vaddpd  %ymm3, %ymm6, %ymm6
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Lfour

        # ---------------- scalar tail (0..3 columns) --------------------
.Lscalar:
        cmpq    %rdi, %rax
        jae     .Ldot
        .p2align 4
.Lsloop:
        vmovsd  (%rdx,%rax,8), %xmm5            /* a = A[i][j]          */
        vmulsd  %xmm4, %xmm5, %xmm1             /* t = a * r[i]         */
        vaddsd  (%rcx,%rax,8), %xmm1, %xmm0     /* s[j] += t            */
        vmovsd  %xmm0, (%rcx,%rax,8)
        vmulsd  (%r9,%rax,8), %xmm5, %xmm3      /* a * p[j]             */
        vaddsd  %xmm3, %xmm10, %xmm10
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .Lsloop

        # ---------------- horizontal reduction -> q[i] ------------------
.Ldot:
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm8, %ymm6, %ymm6
        vaddpd  %ymm9, %ymm6, %ymm6
        vextractf128 $1, %ymm6, %xmm7           /* high half          */
        vaddpd  %xmm7, %xmm6, %xmm6             /* [x0+x2, x1+x3]     */
        vpermilpd $1, %xmm6, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6             /* total              */
        vaddsd  %xmm10, %xmm6, %xmm6            /* + scalar tail      */
        vmovsd  %xmm6, (%r8)                    /* q[i] = total       */

        # ---------------- next row --------------------------------------
        addq    $8, %r8                         /* next q element      */
        addq    $8, %r10                        /* next r element      */
        leaq    (%rdx,%rdi,8), %rdx             /* next row of A       */
        decq    %rsi
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
