/* spmv: y = A*x  for A in CSR format
 *
 * void spmv(long nrows,            // %rdi
 *           long ncols,            // %rsi  (unused)
 *           const long *rowptr,    // %rdx
 *           const long *col,       // %rcx
 *           const double *val,     // %r8
 *           const double *x,       // %r9
 *           double *y)             // 8(%rsp) at entry
 *
 * The inner accumulation is kept strictly sequential (one dependent
 * chain of vaddsd), so the result is bit-identical to the reference C
 * code.  The loop is unrolled 4x: the four index loads, the four
 * gathers of x[] and the four multiplies are independent, only the
 * additions are chained.
 */

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %r10           /* y */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r11, %r11              /* i = 0 */

    .p2align 4
.Lrow:
    movq    (%rdx,%r11,8), %rax     /* k   = rowptr[i]     */
    movq    8(%rdx,%r11,8), %rbx    /* end = rowptr[i+1]   */
    vxorpd  %xmm0, %xmm0, %xmm0     /* s = 0.0             */

    leaq    -3(%rbx), %r13          /* limit for 4x block  */
    cmpq    %r13, %rax
    jge     .Ltailchk

    .p2align 4
.L4:
    movq    (%rcx,%rax,8), %r12     /* col[k+0] */
    movq    8(%rcx,%rax,8), %r14    /* col[k+1] */
    vmovsd  (%r9,%r12,8), %xmm1     /* x[col[k+0]] */
    vmovsd  (%r9,%r14,8), %xmm2     /* x[col[k+1]] */
    movq    16(%rcx,%rax,8), %r12   /* col[k+2] */
    movq    24(%rcx,%rax,8), %r14   /* col[k+3] */
    vmovsd  (%r9,%r12,8), %xmm3     /* x[col[k+2]] */
    vmovsd  (%r9,%r14,8), %xmm4     /* x[col[k+3]] */

    vmulsd  (%r8,%rax,8), %xmm1, %xmm1
    vmulsd  8(%r8,%rax,8), %xmm2, %xmm2
    vmulsd  16(%r8,%rax,8), %xmm3, %xmm3
    vmulsd  24(%r8,%rax,8), %xmm4, %xmm4

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0

    addq    $4, %rax
    cmpq    %r13, %rax
    jl      .L4

.Ltailchk:
    cmpq    %rbx, %rax
    jge     .Lstore

    .p2align 4
.Ltail:
    movq    (%rcx,%rax,8), %r12     /* col[k] */
    vmovsd  (%r8,%rax,8), %xmm1     /* val[k] */
    vmulsd  (%r9,%r12,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rbx, %rax
    jl      .Ltail

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)    /* y[i] = s */
    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Lrow

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
