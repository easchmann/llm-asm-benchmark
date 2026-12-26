/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * Computes y = M * x, where M is stored in CSR format:
 *   rowptr : nrows+1 longs (rowptr[i] .. rowptr[i+1]-1 are the nonzeros of row i)
 *   col    : column index of every nonzero
 *   val    : value of every nonzero
 *   x      : ncols doubles (input)
 *   y      : nrows doubles (output, overwritten for every row)
 *
 * x86-64 Linux, System V AMD64 ABI, GNU assembler, AT&T syntax (AVX encoding
 * for the scalar double arithmetic; no callee-saved register is used, so no
 * prologue/epilogue register saving is required and rsp is never modified).
 *
 * Argument registers on entry:
 *   rdi = nrows, rsi = ncols (unused: every col[j] is a valid index into x),
 *   rdx = rowptr, rcx = col, r8 = val, r9 = x,
 *   8(%rsp) = y  (7th argument).
 *
 * Registers live across the row loop:
 *   rdx  = rowptr walker, pointing at rowptr[i] for the current row
 *   rdi  = &rowptr[nrows]  (exclusive end of the row loop)
 *   rcx  = col walker      (advanced in lockstep with the nonzeros)
 *   r8   = val walker      (advanced in lockstep with the nonzeros)
 *   r9   = base pointer of x (never changes)
 *   r10  = y walker (loaded from 8(%rsp) once)
 *
 * Scratch:
 *   rax  = number of nonzeros of the current row that are still to be done
 *   r11  = temporary column index
 *   xmm0..xmm3 = four independent accumulators for the row sum
 *   xmm4       = temporary product
 *
 * For each row  y[i] = sum_{j=rowptr[i]}^{rowptr[i+1]-1} val[j] * x[col[j]];
 * empty rows get an explicit +0.0 (y's initial content is undefined).
 */

        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        movq    8(%rsp), %r10              /* r10 = y (base of the output) */
        leaq    (%rdx,%rdi,8), %rdi        /* rdi = &rowptr[nrows] (row bound)
                                            * rdx still points at rowptr       */

        .p2align 4
.Lrow:
        cmpq    %rdi, %rdx
        jae     .Ldone                     /* all rows processed */

        movq    8(%rdx), %rax              /* p1   = rowptr[i+1] */
        subq    (%rdx), %rax               /* rax  = nnz = p1 - rowptr[i]  */
        addq    $8, %rdx                   /* rp++ : ready for the next row */

        /* four independent accumulators, all initialized to +0.0 */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3

        cmpq    $4, %rax
        jl      .Ltail                     /* short row: only scalar code */

        .p2align 4
.Lmain4:
        /* four nonzeros per iteration, each into its own accumulator;
         * this removes the long serial dependency chain of the row sum and
         * keeps several x-charges in flight. */
        movq    (%rcx), %r11               /* col[j]       */
        vmovsd  (%r8), %xmm4               /* val[j]       */
        vmulsd  (%r9,%r11,8), %xmm4, %xmm4 /* val[j]*x[col[j]] */
        vaddsd  %xmm4, %xmm0, %xmm0

        movq    8(%rcx), %r11
        vmovsd  8(%r8), %xmm4
        vmulsd  (%r9,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1

        movq    16(%rcx), %r11
        vmovsd  16(%r8), %xmm4
        vmulsd  (%r9,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        movq    24(%rcx), %r11
        vmovsd  24(%r8), %xmm4
        vmulsd  (%r9,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3

        addq    $32, %rcx                  /* col  walker: 4 longs          */
        addq    $32, %r8                   /* val  walker: 4 doubles        */
        subq    $4, %rax
        cmpq    $4, %rax
        jge     .Lmain4

        /* fall through: 0 .. 3 nonzeros left */
.Ltail:
        testq   %rax, %rax
        je      .Lreduce
.Ltail1:
        movq    (%rcx), %r11
        vmovsd  (%r8), %xmm4
        vmulsd  (%r9,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $8, %rcx
        addq    $8, %r8
        decq    %rax
        jne     .Ltail1

.Lreduce:
        /* combine the four partial sums: (a0+a1) + (a2+a3) */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

        vmovsd  %xmm0, (%r10)              /* y[i] = row sum (0.0 if empty) */
        addq    $8, %r10                   /* y walker ++ */
        jmp     .Lrow

.Ldone:
        ret

        .size   spmv, .-spmv

        .section        .note.GNU-stack,"",@progbits
