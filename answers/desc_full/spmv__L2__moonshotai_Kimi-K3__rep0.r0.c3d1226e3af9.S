/* spmv: y = M x for a CSR sparse matrix.
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     [rsp+8] = y   (7th argument on the stack)
 */
    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %r10          /* r10 = y                         */
    leaq    (%rdx,%rdi,8), %rdi    /* rdi = &rowptr[nrows] (end ptr)  */

.Lrow_loop:
    cmpq    %rdi, %rdx
    jae     .Ldone                 /* all rows done                   */
    movq    (%rdx), %rax           /* rax = j  = rowptr[i]            */
    movq    8(%rdx), %r11          /* r11 = je = rowptr[i+1]          */
    xorpd   %xmm0, %xmm0           /* sum = 0.0                       */
    cmpq    %r11, %rax
    jge     .Lrow_done             /* empty row -> store 0.0          */

.Linner_loop:
    movq    (%rcx,%rax,8), %rsi    /* rsi = col[j]                    */
    movsd   (%r9,%rsi,8), %xmm1    /* xmm1 = x[col[j]]                */
    mulsd   (%r8,%rax,8), %xmm1    /* xmm1 = val[j] * x[col[j]]       */
    addsd   %xmm1, %xmm0           /* sum += val[j] * x[col[j]]       */
    addq    $1, %rax               /* j++                             */
    cmpq    %r11, %rax
    jl      .Linner_loop

.Lrow_done:
    movsd   %xmm0, (%r10)          /* y[i] = sum                      */
    addq    $8, %r10               /* ++y                             */
    addq    $8, %rdx               /* ++rowptr                        */
    jmp     .Lrow_loop

.Ldone:
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
