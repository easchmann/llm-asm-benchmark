/* gemver - x86-64 assembly implementation
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1, const double *u2,
 *             const double *v2, double *w, double *x,
 *             const double *y, const double *z);
 *
 * A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
 * x[j]     += beta*A[i*n+j]*y[i]  (sum over i)  and then  x[j] += z[j]
 * w[i]     += alpha*A[i*n+j]*x[j] (sum over j)
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI, uses only AVX
 * (256-bit element-wise work) plus the registers of the normal ABI.
 *
 * Body register usage:
 *   rbx = n                rbp = 8*n (row step)
 *   rdi = A base           rax = current A row pointer
 *   r12 = w                r13 = x
 *   r14 = y                r15 = z
 *   r11 = n & ~3           r10 = j
 *   rcx = v1 base          rsi = v2 base
 *   rdx = advancing u1 / y pointer, r8 = advancing u2 pointer
 *   0(rsp) = alpha, 8(rsp) = beta
 */

        .text
        .globl  gemver
        .type   gemver, @function

gemver:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* incoming: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1,
         *           rcx=v1, r8=u2, r9=v2
         *           8(rsp_entry)=w, 16=x, 24=y, 32=z
         */
        movq    %rdi, %rbx              /* n                */
        movq    %rsi, %rdi              /* A  base          */
        movq    %r9,  %rsi              /* v2 base          */

        /* after 6 pushes: w=56(rsp) x=64(rsp) y=72(rsp) z=80(rsp) */
        movq    56(%rsp), %r12
        movq    64(%rsp), %r13
        movq    72(%rsp), %r14
        movq    80(%rsp), %r15

        movq    %rbx, %rbp
        shlq    $3,   %rbp              /* row step = 8*n   */

        subq    $16,  %rsp              /* locals: alpha, beta */
        vmovsd  %xmm0, 0(%rsp)
        vmovsd  %xmm1, 8(%rsp)

        movq    %rbx, %r11
        andq    $-4,  %r11              /* vector trip count = n & ~3 */

/* ====================================================================
 * Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * ==================================================================== */
        movq    %rbx, %r9               /* rows left        */
        movq    %rdi, %rax              /* A row pointer    */

.Lp1_row:
        vbroadcastsd (%rdx), %ymm2      /* u1[i] * * * *    */
        vbroadcastsd (%r8),  %ymm3      /* u2[i] * * * *    */
        addq    $8, %rdx
        addq    $8, %r8

        xorq    %r10, %r10
        testq   %r11, %r11
        je      .Lp1_tail

.Lp1_vec:
        vmovupd (%rcx,%r10,8), %ymm4        /* v1[j..j+3]      */
        vmovupd (%rsi,%r10,8), %ymm5        /* v2[j..j+3]      */
        vmulpd  %ymm2, %ymm4, %ymm4         /* t1 = u1[i]*v1   */
        vaddpd  (%rax,%r10,8), %ymm4, %ymm6 /* A + t1          */
        vmulpd  %ymm3, %ymm5, %ymm5         /* t2 = u2[i]*v2   */
        vaddpd  %ymm5, %ymm6, %ymm6         /* (A + t1) + t2   */
        vmovupd %ymm6, (%rax,%r10,8)
        addq    $4, %r10
        cmpq    %r11, %r10
        jb      .Lp1_vec

.Lp1_tail:
        cmpq    %rbx, %r10
        jae     .Lp1_next

.Lp1_tail_loop:
        vmovsd  (%rcx,%r10,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  (%rax,%r10,8), %xmm4, %xmm6
        vmovsd  (%rsi,%r10,8), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, (%rax,%r10,8)
        incq    %r10
        cmpq    %rbx, %r10
        jb      .Lp1_tail_loop

.Lp1_next:
        addq    %rbp, %rax              /* next row of A    */
        decq    %r9
        jne     .Lp1_row

/* ====================================================================
 * Phase 2a:  x[j] += beta * A[i][j] * y[i]     for all i, then j
 * ==================================================================== */
        vbroadcastsd 8(%rsp), %ymm11    /* beta broadcast   */
        movq    %rbx, %r9               /* rows left        */
        movq    %rdi, %rax              /* A row pointer    */
        movq    %r14, %rdx              /* y pointer        */

.Lp2_row:
        vbroadcastsd (%rdx), %ymm10     /* y[i] * * * *     */
        addq    $8, %rdx

        xorq    %r10, %r10
        testq   %r11, %r11
        je      .Lp2_tail

.Lp2_vec:
        vmovupd (%rax,%r10,8), %ymm4
        vmulpd  %ymm11, %ymm4, %ymm4    /* beta * A[i][j]   */
        vmulpd  %ymm10, %ymm4, %ymm4    /*       * y[i]     */
        vaddpd  (%r13,%r10,8), %ymm4, %ymm5
        vmovupd %ymm5, (%r13,%r10,8)
        addq    $4, %r10
        cmpq    %r11, %r10
        jb      .Lp2_vec

.Lp2_tail:
        cmpq    %rbx, %r10
        jae     .Lp2_next

.Lp2_tail_loop:
        vmovsd  (%rax,%r10,8), %xmm4
        vmulsd  8(%rsp), %xmm4, %xmm4   /* beta * A[i][j]   */
        vmulsd  %xmm10, %xmm4, %xmm4    /*       * y[i]     */
        vaddsd  (%r13,%r10,8), %xmm4, %xmm5
        vmovsd  %xmm5, (%r13,%r10,8)
        incq    %r10
        cmpq    %rbx, %r10
        jb      .Lp2_tail_loop

.Lp2_next:
        addq    %rbp, %rax
        decq    %r9
        jne     .Lp2_row

/* ====================================================================
 * Phase 2b:  x[j] += z[j]
 * ==================================================================== */
        xorq    %r10, %r10
        testq   %r11, %r11
        je      .Lz_tail

.Lz_vec:
        vmovupd (%r13,%r10,8), %ymm4
        vaddpd  (%r15,%r10,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%r10,8)
        addq    $4, %r10
        cmpq    %r11, %r10
        jb      .Lz_vec

.Lz_tail:
        cmpq    %rbx, %r10
        jae     .Lphase3

.Lz_tail_loop:
        vmovsd  (%r13,%r10,8), %xmm4
        vaddsd  (%r15,%r10,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%r10,8)
        incq    %r10
        cmpq    %rbx, %r10
        jb      .Lz_tail_loop

/* ====================================================================
 * Phase 3:  w[i] += alpha * A[i][j] * x[j]   accumulated in j order
 * ==================================================================== */
.Lphase3:
        movq    %rdi, %rax              /* A row pointer    */
        movq    %rbx, %r9               /* rows left        */

.Lp3_row:
        vmovsd  (%r12), %xmm4           /* w[i]             */
        xorq    %r10, %r10

.Lp3_j:
        vmovsd  (%rax,%r10,8), %xmm5        /* A[i][j]        */
        vmulsd  0(%rsp), %xmm5, %xmm5      /* alpha * A      */
        vmulsd  (%r13,%r10,8), %xmm5, %xmm5/*        * x[j]  */
        vaddsd  %xmm5, %xmm4, %xmm4
        incq    %r10
        cmpq    %rbx, %r10
        jb      .Lp3_j

        vmovsd  %xmm4, (%r12)           /* store w[i]       */
        addq    %rbp, %rax              /* next row of A    */
        addq    $8,   %r12              /* next w[i]        */
        decq    %r9
        jne     .Lp3_row

/* ------------------------------ epilogue ------------------------- */
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
