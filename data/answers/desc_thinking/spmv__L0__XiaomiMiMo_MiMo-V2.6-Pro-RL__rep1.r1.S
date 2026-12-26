/* =====================================================================
 * spmv() :  y = A * x  with A given in CSR format
 *
 *   void spmv(long nrows, long ncols,
 *             const long *rowptr, const long *col,
 *             const double *val, const double *x, double *y);
 *
 * System V AMD64:  rdi = nrows,  rsi = ncols (unused),
 *                  rdx = rowptr, rcx = col,  r8 = val,  r9 = x,
 *                  y    = 8(%rsp)
 *
 * Per row:
 *   for k = rowptr[i] .. rowptr[i+1]-1 :  s += val[k] * x[col[k]]
 *   y[i] = s      (empty rows give exactly +0.0)
 *
 * Strategy:
 *   - nonzeros are processed in blocks of 8 with two 4-lane accumulators.
 *     The four x-values of each half block are obtained with two scalar
 *     loads (vmovsd + vmovhpd), so no gather is required.
 *   - remaining nonzeros (0 .. 7 of a row) are accumulated scalar.
 *   - the vector lanes are horizontally reduced and added to the scalar
 *     remainder; the result is stored to y[i].
 *
 * Registers:
 *   rdi  rows left          rax  k (current nonzero index)
 *   rdx  rowptr cursor      r10  k_end = rowptr[i+1]
 *   rcx  col base           rsi  scratch / loop limit
 *   r8   val base           r12..r15  column-index temporaries
 *   r9   x base             r11  y cursor
 *   ymm0 / ymm1  vector accumulators,  xmm0[0] row sum
 * */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r11           /* r11 = y                    */

        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Ldone

        .p2align 4
.LrowLoop:
        movq    (%rdx), %rax            /* k = rowptr[i]              */
        movq    8(%rdx), %r10           /* k_end = rowptr[i+1]        */
        addq    $8, %rdx                /* rowptr++                   */
        cmpq    %r10, %rax
        jge     .LemptyRow              /* empty row -> y[i] = +0.0   */

        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1

        movq    %r10, %rsi
        subq    %rax, %rsi              /* n = k_end - k              */
        cmpq    $8, %rsi
        jb      .Lreduce                /* n < 8 : scalar parts only  */

        leaq    -8(%r10), %rsi          /* last k of a full 8-block   */

        .p2align 4
.Lblock8:
        /* ---- nonzeros k .. k+3 --------------------------------- */
        movq    (%rcx,%rax,8),   %r12  /* c0 = col[k]                */
        movq    8(%rcx,%rax,8),  %r13  /* c1 = col[k+1]              */
        movq    16(%rcx,%rax,8), %r14  /* c2 = col[k+2]              */
        movq    24(%rcx,%rax,8), %r15  /* c3 = col[k+3]              */
        vmovsd  (%r9,%r12,8), %xmm2    /* x[c0]                      */
        vmovhpd (%r9,%r13,8), %xmm2, %xmm2      /* [x[c0], x[c1]]     */
        vmovsd  (%r9,%r14,8), %xmm3    /* x[c2]                      */
        vmovhpd (%r9,%r15,8), %xmm3, %xmm3      /* [x[c2], x[c3]]     */
        vinsertf128 $1, %xmm3, %ymm2, %ymm2     /* 4 x-values         */
        vmovupd (%r8,%rax,8), %ymm4    /* val[k .. k+3]              */
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        /* ---- nonzeros k+4 .. k+7 ------------------------------- */
        movq    32(%rcx,%rax,8), %r12
        movq    40(%rcx,%rax,8), %r13
        movq    48(%rcx,%rax,8), %r14
        movq    56(%rcx,%rax,8), %r15
        vmovsd  (%r9,%r12,8), %xmm2
        vmovhpd (%r9,%r13,8), %xmm2, %xmm2
        vmovsd  (%r9,%r14,8), %xmm3
        vmovhpd (%r9,%r15,8), %xmm3, %xmm3
        vinsertf128 $1, %xmm3, %ymm2, %ymm2
        vmovupd 32(%r8,%rax,8), %ymm4
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1

        addq    $8, %rax
        cmpq    %rsi, %rax
        jle     .Lblock8

.Lreduce:                               /* horizontal sum of ymm0/1   */
        vaddpd      %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd      %xmm1, %xmm0, %xmm0
        vpermilpd   $1, %xmm0, %xmm1
        vaddsd      %xmm1, %xmm0, %xmm0 /* s in xmm0[0]               */

        cmpq    %r10, %rax
        jge     .Lstore

        .p2align 4
.Ltail:                                 /* scalar remainder k..k_end-1*/
        vmovsd  (%r8,%rax,8), %xmm1     /* val[k]                     */
        movq    (%rcx,%rax,8), %rsi     /* col[k]                     */
        vmulsd  (%r9,%rsi,8), %xmm1, %xmm1      /* * x[col[k]]        */
        vaddsd  %xmm1, %xmm0, %xmm0     /* s += ...                   */
        addq    $1, %rax
        cmpq    %r10, %rax
        jl      .Ltail

.Lstore:
        vmovsd  %xmm0, (%r11)           /* y[i] = s                   */
        addq    $8, %r11                /* y++                        */
        subq    $1, %rdi                /* nrows--                    */
        jnz     .LrowLoop
        jmp     .Ldone

.LemptyRow:
        vpxor   %xmm0, %xmm0, %xmm0
        jmp     .Lstore

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        vzeroupper
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
