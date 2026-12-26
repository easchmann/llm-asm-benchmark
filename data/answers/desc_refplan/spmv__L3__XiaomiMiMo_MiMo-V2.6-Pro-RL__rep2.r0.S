/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col, const double *val,
 *           const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   %rdi = nrows, %rsi = ncols, %rdx = rowptr, %rcx = col,
 *   %r8  = val,   %r9  = x,      8(%rsp) = y
 *
 * y is output-only and every entry must be written, even for empty rows.
 * Only caller-saved registers are used; no stack frame is needed.
 */
        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r10           /* %r10 = y                       */

.Lrow_loop:
        testq   %rdi, %rdi              /* while (nrows > 0)              */
        jle     .Ldone

        movq    (%rdx), %rax            /* k   = rowptr[i]                */
        movq    8(%rdx), %rsi           /* end = rowptr[i+1]              */
        vxorpd  %xmm0, %xmm0, %xmm0     /* sum = 0.0                      */

        cmpq    %rsi, %rax              /* k >= end ?  (empty row)        */
        jge     .Lstore

.Lnnz_loop:
        movq    (%rcx,%rax,8), %r11     /* %r11 = col[k]                  */
        vmovsd  (%r8,%rax,8), %xmm1     /* %xmm1 = val[k]                 */
        vmulsd  (%r9,%r11,8), %xmm1, %xmm1  /* *, x[col[k]]               */
        vaddsd  %xmm1, %xmm0, %xmm0     /* sum += product                 */
        addq    $1, %rax                /* k++                            */
        cmpq    %rsi, %rax
        jl      .Lnnz_loop              /* while (k < end)                */

.Lstore:
        vmovsd  %xmm0, (%r10)           /* y[i] = sum                     */
        addq    $8, %rdx                /* rowptr++                       */
        addq    $8, %r10                /* y++                            */
        subq    $1, %rdi                /* nrows--                        */
        jg      .Lrow_loop

.Ldone:
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
