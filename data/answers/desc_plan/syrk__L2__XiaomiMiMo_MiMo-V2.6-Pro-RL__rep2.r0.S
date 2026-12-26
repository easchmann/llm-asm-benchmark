/* ---------------------------------------------------------------------
 *  syrk  --  C = alpha * A * A^T + beta * C   (lower triangle of C only)
 *
 *  void syrk(long n, long m, double alpha, double beta,
 *            double *C, const double *A);
 *
 *  System V AMD64 ABI:  n=%rdi  m=%rsi  alpha=%xmm0  beta=%xmm1
 *                       C=%rdx  A=%rcx
 *
 *  C is n x n row-major, A is n x m row-major.
 *  Only entries C[i][j] with j <= i are read/written.
 * --------------------------------------------------------------------- */

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---- constants --------------------------------------------- */
        movq    %rdi, %rbp              /* rbp = n (row loop bound)    */
        movq    %rdi, %r12
        shlq    $3, %r12                /* r12 = 8*n  (C row stride)   */
        movq    %rsi, %r13
        shlq    $3, %r13                /* r13 = 8*m  (A row stride)   */

        movq    %rcx, %rdi              /* rdi = A (base of A)         */
        movq    %rcx, %r14              /* r14 = pA_i                  */
        movq    %rdx, %r15              /* r15 = pC_i                  */

        vmovapd %xmm0, %xmm8            /* alpha                       */
        vmovapd %xmm1, %xmm9            /* beta                        */

        /* inner trip counts derived from m                            */
        movq    %rsi, %rcx
        shrq    $4, %rcx                /* rcx = m>>4      (16 elts)   */
        movq    %rsi, %rax
        andq    $3, %rax
        movq    %rax, %r8               /* r8  = m&3       (tail)      */
        movq    %rsi, %rax
        shrq    $2, %rax
        andq    $3, %rax
        movq    %rax, %r11              /* r11 = (m>>2)&3  (4 elts)    */

        /* mask: all ones unless beta is a true zero (BLAS beta==0 rule) */
        vxorpd  %xmm2, %xmm2, %xmm2     /* +0.0                        */
        vcomisd %xmm2, %xmm9            /* compare beta with 0         */
        sete    %al                     /* 1 if beta == 0 or NaN       */
        setp    %bl                     /* 1 if unordered (NaN)        */
        xorb    %bl, %al                /* 1 iff beta is really zero   */
        movzbq  %al, %rdx
        decq    %rdx                    /* -1 if beta != 0, else 0     */
        vmovq   %rdx, %xmm10            /* scalar mask in low 64 bits  */

        /* ---- outer loop over rows i = 0 .. n-1 --------------------- */
        xorq    %rax, %rax              /* rax = i                     */
.Li:
        leaq    1(%rax), %rbx           /* rbx = i+1 j-iterations      */
        movq    %rdi, %rsi              /* rsi = pA_j = A              */
        movq    %r15, %rdx              /* rdx  = pC  = &C[i][0]       */

        /* ---- middle loop over j = 0 .. i --------------------------- */
.Lj:
        /* dot( row i of A , row j of A ), k = 0 .. m-1                */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        xorq    %r9, %r9                /* byte offset into the rows   */

        movq    %rcx, %r10
        testq   %r10, %r10
        jz      .Ldone_quad
.Lquad:
        vmovupd (%r14,%r9), %ymm4
        vmovupd (%rsi,%r9), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0

        vmovupd 32(%r14,%r9), %ymm4
        vmovupd 32(%rsi,%r9), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1

        vmovupd 64(%r14,%r9), %ymm4
        vmovupd 64(%rsi,%r9), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2

        vmovupd 96(%r14,%r9), %ymm4
        vmovupd 96(%rsi,%r9), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3

        addq    $128, %r9
        decq    %r10
        jnz     .Lquad
.Ldone_quad:

        movq    %r11, %r10              /* remaining 4-wide steps      */
        testq   %r10, %r10
        jz      .Ldone_vrem
.Lvrem:
        vmovupd (%r14,%r9), %ymm4
        vmovupd (%rsi,%r9), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        addq    $32, %r9
        decq    %r10
        jnz     .Lvrem
.Ldone_vrem:

        vxorpd  %ymm7, %ymm7, %ymm7    /* scalar tail accumulator     */
        movq    %r8, %r10               /* m&3 remaining elements      */
        testq   %r10, %r10
        jz      .Ldone_tail
.Ltail:
        vmovsd  (%r14,%r9), %xmm4
        vmovsd  (%rsi,%r9), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm7, %xmm7
        addq    $8, %r9
        decq    %r10
        jnz     .Ltail
.Ldone_tail:

        /* ---- horizontal reduction ---------------------------------- */
        vaddpd    %ymm1, %ymm0, %ymm0
        vaddpd    %ymm3, %ymm2, %ymm2
        vaddpd    %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd    %xmm1, %xmm0, %xmm0   /* [a, b]                      */
        vunpckhpd %xmm0, %xmm0, %xmm2   /* [b, b]                      */
        vaddsd    %xmm2, %xmm0, %xmm0   /* a + b                       */
        vaddsd    %xmm7, %xmm0, %xmm0   /* + scalar tail               */

        /* ---- C[i][j] = alpha*dot + beta*C[i][j] -------------------- */
        vmulsd  %xmm8, %xmm0, %xmm3     /* alpha * dot                 */
        vmovsd  (%rdx), %xmm1
        vandpd  %xmm10, %xmm1, %xmm1    /* drop C if beta == 0         */
        vmulsd  %xmm9, %xmm1, %xmm1     /* beta * C[i][j]              */
        vaddsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdx)           /* single double: j <= i only  */

        /* ---- next column ------------------------------------------ */
        addq    $8, %rdx                /* pC   += 8                   */
        addq    %r13, %rsi              /* pA_j += 8*m                 */
        decq    %rbx
        jnz     .Lj

        /* ---- next row --------------------------------------------- */
        addq    %r13, %r14              /* pA_i += 8*m                 */
        addq    %r12, %r15              /* pC_i += 8*n                 */
        incq    %rax
        cmpq    %rbp, %rax
        jl      .Li

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   syrk, .-syrk
