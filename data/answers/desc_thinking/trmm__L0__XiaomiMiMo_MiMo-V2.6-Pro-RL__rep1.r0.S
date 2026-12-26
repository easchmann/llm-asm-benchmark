        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        /*
         * void trmm(long m, long n, double alpha, const double *A, double *B)
         *
         * B = alpha * (A * B)   with A unit lower triangular (diag = 1),
         * only A[k][i] for k > i is used.  A is m x m, B is m x n, row-major.
         *
         * Implementation: for every block of columns of B we walk the rows
         * i = 0 .. m-1 and, for each k > i, add A[k][i] * B[k][j] into B[i][j]
         * (a "saxpy" over j).  Rows k > i are still untouched at that moment,
         * B[i] is finally scaled by alpha.
         *
         * Columns are processed in blocks of 32 (8 ymm accumulators, so the
         * partial row B[i] stays in registers across all k), the remaining
         * n & 31 columns use a streaming vector/scalar loop.
         * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512),
         * no other function is called.
         */

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp                    /* scratch for alpha broadcast */

        /* arguments: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B */
        vmovsd          %xmm0, (%rsp)
        vbroadcastsd    (%rsp), %ymm15       /* ymm15 = alpha */

        leaq    0(,%rdi,8), %rbx             /* rbx = strideA = m*8         */
        leaq    0(,%rsi,8), %rbp             /* rbp = strideB = n*8         */
        movq    %rdx, %r8                    /* r8  = A base                */
        movq    %rcx, %r9                    /* r9  = B base                */

        movq    %r9, %r11                    /* r11 = &B[0][j0]             */
        movq    %rsi, %r10
        shrq    $5, %r10                     /* r10 = number of 32-col tiles */
        jz      .Ltail_begin

/* ---------------------------------------------------------------
 *  Full 32-column tiles:  ymm0..ymm7 hold B[i][j0 .. j0+31].
 * ------------------------------------------------------------- */
.Ltile_j:                                    /* r10 = tiles left, r11 = &B[0][j0] */
        movq    %rdi, %r15                   /* i counter = m                */
        leaq    (%r8,%rbx), %r12             /* r12 = &A[i+1][i]  (i = 0)    */
        movq    %r11, %r14                   /* r14 = &B[i][j0]              */

.Ltile_i:
        movq    %r15, %rax
        decq    %rax                         /* rax = #k = m - i - 1         */
        vmovupd (%r14),     %ymm0
        vmovupd 32(%r14),   %ymm1
        vmovupd 64(%r14),   %ymm2
        vmovupd 96(%r14),   %ymm3
        vmovupd 128(%r14),  %ymm4
        vmovupd 160(%r14),  %ymm5
        vmovupd 192(%r14),  %ymm6
        vmovupd 224(%r14),  %ymm7
        testq   %rax, %rax
        jz      .Ltile_scale                 /* i == m-1: no A contributions */

        movq    %r12, %rdx                   /* rdx = &A[k][i]   (walking)   */
        leaq    (%r14,%rbp), %rcx            /* rcx = &B[k][j0]  (walking)   */

.Ltile_k:
        vbroadcastsd (%rdx), %ymm10          /* ymm10 = A[k][i]              */
        vmovupd (%rcx),     %ymm8
        vmovupd 32(%rcx),   %ymm9
        vmulpd  %ymm10, %ymm8, %ymm8
        vmulpd  %ymm10, %ymm9, %ymm9
        vaddpd  %ymm8,  %ymm0, %ymm0
        vaddpd  %ymm9,  %ymm1, %ymm1

        vmovupd 64(%rcx),   %ymm8
        vmovupd 96(%rcx),   %ymm9
        vmulpd  %ymm10, %ymm8, %ymm8
        vmulpd  %ymm10, %ymm9, %ymm9
        vaddpd  %ymm8,  %ymm2, %ymm2
        vaddpd  %ymm9,  %ymm3, %ymm3

        vmovupd 128(%rcx),  %ymm8
        vmovupd 160(%rcx),  %ymm9
        vmulpd  %ymm10, %ymm8, %ymm8
        vmulpd  %ymm10, %ymm9, %ymm9
        vaddpd  %ymm8,  %ymm4, %ymm4
        vaddpd  %ymm9,  %ymm5, %ymm5

        vmovupd 192(%rcx),  %ymm8
        vmovupd 224(%rcx),  %ymm9
        vmulpd  %ymm10, %ymm8, %ymm8
        vmulpd  %ymm10, %ymm9, %ymm9
        vaddpd  %ymm8,  %ymm6, %ymm6
        vaddpd  %ymm9,  %ymm7, %ymm7

        addq    %rbx, %rdx                   /* next row of A (same column)  */
        addq    %rbp, %rcx                   /* next row of B (same tile)    */
        decq    %rax
        jnz     .Ltile_k

.Ltile_scale:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vmulpd  %ymm15, %ymm4, %ymm4
        vmulpd  %ymm15, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm6, %ymm6
        vmulpd  %ymm15, %ymm7, %ymm7
        vmovupd %ymm0, (%r14)
        vmovupd %ymm1, 32(%r14)
        vmovupd %ymm2, 64(%r14)
        vmovupd %ymm3, 96(%r14)
        vmovupd %ymm4, 128(%r14)
        vmovupd %ymm5, 160(%r14)
        vmovupd %ymm6, 192(%r14)
        vmovupd %ymm7, 224(%r14)

        addq    %rbp, %r14                   /* B row i+1                    */
        addq    %rbx, %r12                   /* A column i -> i+1            */
        addq    $8,   %r12
        decq    %r15
        jnz     .Ltile_i

        addq    $256, %r11                   /* next 32-column block of B    */
        decq    %r10
        jnz     .Ltile_j
        /* fall through: r11 = &B[0][tail0] */

/* ---------------------------------------------------------------
 *  Remaining n & 31 columns.
 *  r8  = w/4 (vector chunks), r9 = w%4 (scalars), rdi = tail0*8
 * ------------------------------------------------------------- */
.Ltail_begin:
        movq    %rsi, %r10
        andq    $31, %r10                    /* w = n & 31                   */
        jz      .Ldone

        movq    %rdi, %r15                   /* i counter = m                */
        leaq    (%r8,%rbx), %r12             /* r12 = &A[i+1][i] (i = 0)     */
        movq    %r11, %r14                   /* r14 = &B[i][tail0]           */

        movq    %r10, %r8
        shrq    $2, %r8                      /* r8 = w/4                     */
        movq    %r10, %r9
        andq    $3, %r9                      /* r9 = w%4                     */

        movq    %rsi, %rdi                   /* tail0 byte offset of a row   */
        subq    %r10, %rdi                   /*   = (n - w) * 8              */
        salq    $3, %rdi

.Ltail_i:
        movq    %r15, %rax
        decq    %rax                         /* rax = #k = m - i - 1         */
        testq   %rax, %rax
        jz      .Ltail_scale                 /* i == m-1: only the scaling   */

        movq    %r12, %rdx                   /* rdx = &A[k][i]               */
        leaq    (%r14,%rbp), %rcx            /* rcx = &B[k][tail0]           */

.Ltail_k:
        vbroadcastsd (%rdx), %ymm10          /* ymm10 = A[k][i]              */
        movq    %r14, %r11                   /* r11 walks over B[i] tail     */
        movq    %r8,  %r10
        testq   %r10, %r10
        jz      .Ltail_scal

.Ltail_vec:
        vmovupd (%r11), %ymm0
        vmovupd (%rcx), %ymm1
        vmulpd  %ymm10, %ymm1, %ymm1
        vaddpd  %ymm1,  %ymm0, %ymm0
        vmovupd %ymm0, (%r11)
        addq    $32, %r11
        addq    $32, %rcx
        decq    %r10
        jnz     .Ltail_vec

.Ltail_scal:
        movq    %r9, %r13
        testq   %r13, %r13
        jz      .Ltail_knext

.Ltail_sloop:
        vmovsd  (%r11), %xmm0
        vmovsd  (%rcx), %xmm1
        vmulsd  %xmm10, %xmm1, %xmm1
        vaddsd  %xmm1,  %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
        addq    $8, %r11
        addq    $8, %rcx
        decq    %r13
        jnz     .Ltail_sloop

.Ltail_knext:
        addq    %rbx, %rdx                   /* next A row (same column)     */
        addq    %rdi, %rcx                   /* step from &B[k][n] to        */
                                             /*          &B[k+1][tail0]       */
        decq    %rax
        jnz     .Ltail_k

.Ltail_scale:
        movq    %r14, %r11
        movq    %r8,  %r10
        testq   %r10, %r10
        jz      .Ltail_scale_scal

.Ltail_scale_vec:
        vmovupd (%r11), %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)
        addq    $32, %r11
        decq    %r10
        jnz     .Ltail_scale_vec

.Ltail_scale_scal:
        movq    %r9, %r13
        testq   %r13, %r13
        jz      .Ltail_inext

.Ltail_scale_sloop:
        vmovsd  (%r11), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
        addq    $8, %r11
        decq    %r13
        jnz     .Ltail_scale_sloop

.Ltail_inext:
        addq    %rbp, %r14                   /* B row i+1                    */
        addq    %rbx, %r12                   /* A column i -> i+1            */
        addq    $8,   %r12
        decq    %r15
        jnz     .Ltail_i

.Ldone:
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   trmm, .-trmm
        .section        .note.GNU-stack,"",@progbits
