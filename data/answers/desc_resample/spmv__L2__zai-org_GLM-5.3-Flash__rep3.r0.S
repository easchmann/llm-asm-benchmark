# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Computes y = M*x, where M is a CSR sparse matrix (rowptr/col/val)
# and x is a dense vector of length ncols. y is written only.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX2 (specifically the FMA instruction vfmadd231sd).
#
# Register usage:
#   rdi : row counter (nrows, counts down)
#   rsi : inner-loop index k (reuses the unused 'ncols' argument register)
#   rdx : rowptr pointer (advances one entry per row)
#   r10 : col pointer cursor (advances with k)
#   r11 : val pointer cursor (advances with k)
#   rbx : x (callee-saved)
#   r12 : y (callee-saved; loaded from the stack argument)
#   r14 : end index of current row (callee-saved)
#   rax : column index scratch
#   xmm0: row accumulator, xmm1/xmm2: value / x element

    .text
    .globl spmv
    .type spmv, @function

spmv:
    /* Prologue: save callee-saved registers we use.
       The 7th argument (y) is at original rsp+8; after the two
       pushes below it is at rsp+24. */
    pushq   %rbx
    pushq   %r12
    movq    24(%rsp), %r12          /* y */
    pushq   %r14

    movq    %r9,  %rbx              /* x   */
    movq    %r8,  %r11              /* val */
    movq    %rcx, %r10              /* col cursor */
    /* rdx = rowptr, rdi = nrows (unchanged from entry) */

.Lrow_loop:
    movq    (%rdx),   %rsi          /* k   = rowptr[i]     */
    movq    8(%rdx),  %r14          /* end = rowptr[i+1]   */
    addq    $8,       %rdx          /* advance rowptr      */

    vxorps  %xmm0, %xmm0, %xmm0     /* acc = 0.0 */

    cmpq    %r14, %rsi              /* empty row? */
    jae     .Lstore

.Linner:
    movq    (%r10), %rax            /* c = col[k] */
    addq    $8, %r10
    vmovsd  (%r11), %xmm1           /* v = val[k] */
    addq    $8, %r11
    vmovsd  (%rbx,%rax,8), %xmm2    /* xv = x[c]  */
    /* acc += v * xv   (FMA: dst = dst + op1 * op2 in AT&T order) */
    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rsi
    cmpq    %r14, %rsi
    jb      .Linner

.Lstore:
    vmovsd  %xmm0, (%r12)           /* y[i] = acc */
    addq    $8, %r12
    decq    %rdi
    jne     .Lrow_loop

.Ldone:
    popq    %r14
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv
