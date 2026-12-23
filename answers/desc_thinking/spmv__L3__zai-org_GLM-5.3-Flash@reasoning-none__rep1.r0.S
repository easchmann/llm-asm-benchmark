/* spmv — sparse matrix (CSR) times dense vector: y = A * x
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * System V AMD64 arguments:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,    8(%rsp) = y (7th arg on the stack)
 *
 * ncols is not needed at run time: the column indices stored in col[]
 * are used directly to address x[]. For every row the sum
 *   y[i] = sum_k val[k] * x[col[k]]   (k = rowptr[i] .. rowptr[i+1]-1)
 * is computed with two scalar accumulators, so empty rows simply
 * store 0.0 into y[i].
 */
        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r11          /* y (7th argument, on the stack)   */
        movq    %rdi, %r10             /* remaining row counter            */

.Lrow:                                 /* ---- one row ------------------- */
        movq    (%rdx), %rax           /* start index of this row          */
        movq    8(%rdx), %rsi          /* end index of this row            */
        addq    $8, %rdx               /* advance rowptr                   */
        subq    %rax, %rsi             /* count = end - start              */
        pxor    %xmm0, %xmm0           /* accumulator 0 = 0                */
        pxor    %xmm1, %xmm1           /* accumulator 1 = 0                */
        leaq    (%rcx,%rax,8), %rcx    /* pc = col + start                 */
        leaq    (%r8,%rax,8), %r8      /* pv = val + start                 */
        leaq    (%rcx,%rsi,8), %rsi    /* pc_end = pc + count*8 (= col+end)*/

        /* main: two nonzeros per iteration, two independent accumulators */
.Lpair:
        leaq    16(%rcx), %rax
        cmpq    %rsi, %rax
        jg      .Ltail                 /* fewer than 2 nonzeros left       */
        movsd   0(%r8), %xmm2          /* val[k]                           */
        movsd   8(%r8), %xmm3          /* val[k+1]                         */
        movq    0(%rcx), %rdi          /* col[k]                           */
        movq    8(%rcx), %rax          /* col[k+1]                         */
        mulsd   (%r9,%rdi,8), %xmm2    /* val[k]   * x[col[k]]             */
        mulsd   (%r9,%rax,8), %xmm3    /* val[k+1] * x[col[k+1]]           */
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm1
        addq    $16, %rcx
        addq    $16, %r8
        jmp     .Lpair

        /* tail: 0 or 1 remaining nonzero */
.Ltail:
        cmpq    %rsi, %rcx
        jge     .Ldone                 /* row was empty                    */
        movsd   (%r8), %xmm2           /* val[k]                           */
        movq    (%rcx), %rdi           /* col[k]                           */
        mulsd   (%r9,%rdi,8), %xmm2    /* val[k] * x[col[k]]               */
        addsd   %xmm2, %xmm0
.Ldone:
        addsd   %xmm1, %xmm0           /* combine the two accumulators     */
        movsd   %xmm0, (%r11)          /* y[i] = row sum                   */
        addq    $8, %r11
        decq    %r10
        jne     .Lrow
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
