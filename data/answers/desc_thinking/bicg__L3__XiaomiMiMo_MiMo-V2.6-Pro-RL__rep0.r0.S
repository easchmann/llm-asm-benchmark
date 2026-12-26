/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * Memory layout:
 *   A is an n x m matrix, row-major: A[i*j...] = A[i*m + j]
 *   s, p : m doubles      q, r : n doubles
 *
 * Computation:
 *   s[j] = sum_{i=0..n-1} A[i*m + j] * r[i]      (A^T * r)
 *   q[i] = sum_{j=0..m-1} A[i*m + j] * p[j]      (A   * p)
 *
 * System V AMD64: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r=8(%rsp) [16(%rbp)]
 *
 * Accumulation order of the summations is kept identical to a plain
 * sequential implementation:
 *   - s[] is accumulated over rows i = 0,1,...,n-1 (vectorised over j; the
 *     per-element summation order over i is unchanged),
 *   - q[i] is accumulated over columns j = 0,1,...,m-1 on a single scalar
 *     accumulator, so the result is bit-for-bit the sequential one.
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rcx, %r12              /* r12 = s (base, m doubles)          */
        movq    %r9,  %r13              /* r13 = p (base, m doubles)          */
        movq    16(%rbp), %r15          /* r15 = r (base, n doubles)          */
        movq    %rdi, %r14
        salq    $3, %r14                /* r14 = 8*m = one row of A in bytes  */

        /* ---------------------------------------------------------- */
        /* zero s (m doubles)                                          */
        /* ---------------------------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rdi, %rax              /* rax = m                          */
        movq    %r12, %rcx
        movq    %rax, %r10
        shrq    $2, %r10                /* 4 doubles per ymm store           */
        jz      .Ls_scal
.Ls_vec:
        vmovupd %ymm0, (%rcx)
        addq    $32, %rcx
        decq    %r10
        jnz     .Ls_vec
.Ls_scal:
        movq    %rax, %r10
        andq    $3, %r10                /* remaining doubles (0..3)          */
        jz      .Ls_done
.Ls_sloop:
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rcx
        decq    %r10
        jnz     .Ls_sloop
.Ls_done:

        /* ---------------------------------------------------------- */
        /* zero q (n doubles)                                          */
        /* ---------------------------------------------------------- */
        movq    %rsi, %rax              /* rax = n                          */
        movq    %r8, %rcx
        movq    %rax, %r10
        shrq    $2, %r10
        jz      .Lq_scal
.Lq_vec:
        vmovupd %ymm0, (%rcx)
        addq    $32, %rcx
        decq    %r10
        jnz     .Lq_vec
.Lq_scal:
        movq    %rax, %r10
        andq    $3, %r10
        jz      .Lq_done
.Lq_sloop:
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rcx
        decq    %r10
        jnz     .Lq_sloop
.Lq_done:

        /* ---------------------------------------------------------- */
        /* main loop over rows i = 0 .. n-1                            */
        /*   rdx = &A[i][0]      r15 = &r[i]    r8 = &q[i]              */
        /*   r12 = s base        r13 = p base                           */
        /*   xmm6 = q accumulator, ymm2 = r[i] broadcast                */
        /* ---------------------------------------------------------- */
.Lrow:
        vbroadcastsd (%r15), %ymm2      /* ymm2 = r[i]                      */
        vxorpd  %xmm6, %xmm6, %xmm6     /* q_acc = 0                        */
        xorq    %r10, %r10              /* byte offset j inside the row     */
        movq    %r14, %r11              /* bytes still left in the row      */
        cmpq    $32, %r11
        jb      .Ltail

        /* 4 columns per iteration                                      */
.Lbody:
        vmovupd (%rdx,%r10), %ymm0      /* A[i][j..j+3]                     */
        vmovupd (%r12,%r10), %ymm1      /* s[j..j+3]                        */
        vmulpd  %ymm2, %ymm0, %ymm3     /* A * r[i]                         */
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd %ymm1, (%r12,%r10)      /* s[j..j+3] += A * r[i]            */

        vmovsd  (%rdx,%r10), %xmm3
        vmulsd  (%r13,%r10), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm6, %xmm6
        vmovsd  8(%rdx,%r10), %xmm3
        vmulsd  8(%r13,%r10), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm6, %xmm6
        vmovsd  16(%rdx,%r10), %xmm3
        vmulsd  16(%r13,%r10), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm6, %xmm6
        vmovsd  24(%rdx,%r10), %xmm3
        vmulsd  24(%r13,%r10), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm6, %xmm6

        addq    $32, %r10
        subq    $32, %r11
        cmpq    $32, %r11
        jae     .Lbody

        /* remaining 1..3 columns of the row (scalar)                  */
.Ltail:
        testq   %r11, %r11
        jz      .Lrow_done
.Ltail_loop:
        vmovsd  (%rdx,%r10), %xmm3      /* a = A[i][j]                      */
        vmulsd  %xmm2, %xmm3, %xmm7     /* a * r[i]                         */
        vaddsd  (%r12,%r10), %xmm7, %xmm7
        vmovsd  %xmm7, (%r12,%r10)      /* s[j] += a * r[i]                 */
        vmulsd  (%r13,%r10), %xmm3, %xmm3 /* a * p[j]                       */
        vaddsd  %xmm3, %xmm6, %xmm6     /* q_acc += a * p[j]                */
        addq    $8, %r10
        subq    $8, %r11
        jnz     .Ltail_loop

.Lrow_done:
        vmovsd  %xmm6, (%r8)            /* q[i] = q_acc                     */
        addq    $8, %r8                 /* next q element                   */
        addq    %r14, %rdx              /* next row of A                    */
        addq    $8, %r15                /* next r element                   */
        decq    %rsi
        jnz     .Lrow

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
