/*
 * spmv — dense-vector product with a sparse matrix in CSR format.
 *
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col, const double *val,
 *           const double *x, double *y);
 *
 * for (long i = 0; i < nrows; i++) {
 *     double s = 0.0;
 *     for (long k = rowptr[i]; k < rowptr[i + 1]; k++)
 *         s += val[k] * x[col[k]];
 *     y[i] = s;
 * }
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.  Leaf function; no calls.
 *
 * On entry:  rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *            r8 = val, r9 = x,  y at [rsp+8] (7th argument over the
 *            return address at [rsp]).
 *
 * Scalar SSE2 double-precision arithmetic only: the row sums are accumulated
 * exactly in the order of the C reference loop, so the results are bit
 * identical to the reference for all inputs.  No vector width is used, hence
 * there is no remainder handling at all: every row length 0, 1, 2, ... is
 * handled by the loop test alone.
 */

        .text
        .globl  spmv
        .type   spmv, @function
        .align  16
spmv:
        /* ---- prologue: save the 5 callee-saved registers we use ---- */
        pushq   %rbx                  /* y walker                        */
        pushq   %r12                  /* rowptr walker                   */
        pushq   %r13                  /* col  base                       */
        pushq   %r14                  /* val  base                       */
        pushq   %r15                  /* x    base                       */
        /* 5 pushes = 40 bytes; at entry rsp % 16 == 8, so now rsp % 16 == 0.
           y is therefore at [rsp + 48] (8 return address + 40 saved).   */

        movq    48(%rsp), %rbx        /* y                               */
        movq    %rdx, %r12            /* rowptr                          */
        movq    %rcx, %r13            /* col                             */
        movq    %r8,  %r14            /* val                             */
        movq    %r9,  %r15            /* x                               */
        /* rdi is still nrows: used as the row countdown (nrows >= 1).   */

        .align  16
.Lrow:
        movq    (%r12), %rax          /* k     = rowptr[i]               */
        movq    8(%r12), %r11         /* k_end = rowptr[i+1] (always in
                                         range: rowptr has nrows+1 elems) */
        xorps   %xmm0, %xmm0          /* s = +0.0                        */

        cmpq    %r11, %rax
        jae     .Lrow_done            /* empty row -> store 0.0          */

        .align  16
.Lnnz:
        movq    (%r13,%rax,8), %r10   /* j = col[k]                      */
        movsd   (%r14,%rax,8), %xmm1  /* val[k]                          */
        mulsd   (%r15,%r10,8), %xmm1  /* val[k] * x[col[k]]              */
        addsd   %xmm1, %xmm0          /* s += ...                        */
        addq    $1, %rax              /* k++                             */
        cmpq    %r11, %rax
        jb      .Lnnz                 /* unsigned k < k_end              */

.Lrow_done:
        movsd   %xmm0, (%rbx)         /* y[i] = s                        */
        addq    $8, %rbx              /* y++                             */
        addq    $8, %r12              /* rowptr++ (one long per row)     */
        subq    $1, %rdi              /* nrows--                         */
        jnz     .Lrow

        /* ---- epilogue: restore, return void ---- */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
