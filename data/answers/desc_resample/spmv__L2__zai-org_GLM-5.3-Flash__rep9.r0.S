/* spmv: y = M*x for CSR sparse matrix M (double precision).
 * void spmv(long nrows, long ncols, const long *rowptr,
 *           const long *col, const double *val,
 *           const double *x, double *y)
 *
 * System V AMD64 args:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8 = val, r9 = x, [rsp+8] = y
 */
    .text
    .globl spmv
    .type spmv, @function

spmv:
    /* Load y (7th argument, on the stack) before pushing anything. */
    mov 8(%rsp), %r10              /* r10 = y */

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdx, %r12                 /* r12 = rowptr */
    mov %rcx, %r13                 /* r13 = col */
    mov %r8,  %r14                 /* r14 = val */
    mov %r9,  %r15                 /* r15 = x */
    xor %ebp, %ebp                 /* rbp = i = 0 */

    test %rdi, %rdi
    jle .Ldone                     /* nrows == 0: nothing to do */

.Lrow_loop:
    /* Accumulator for this row starts at 0. */
    pxor %xmm0, %xmm0

    /* Fetch row boundaries: rowptr[i] .. rowptr[i+1]-1 */
    mov (%r12,%rbp,8), %rax        /* rax = k = rowptr[i]   */
    lea 1(%rbp), %r11
    mov (%r12,%r11,8), %r11        /* r11 = rowptr[i+1]     */
    cmp %r11, %rax
    jae .Lstore                    /* empty row -> y[i] = 0 */

.Lnz_loop:
    mov (%r13,%rax,8), %rdx        /* rdx = col[k]          */
    vmovsd (%r15,%rdx,8), %xmm1    /* xmm1 = x[col[k]]      */
    vmulsd (%r14,%rax,8), %xmm1, %xmm1  /* xmm1 *= val[k]   */
    vaddsd %xmm1, %xmm0, %xmm0     /* acc += val[k]*x[col[k]] */
    inc %rax
    cmp %r11, %rax
    jb .Lnz_loop

.Lstore:
    vmovsd %xmm0, (%r10)           /* y[i] = acc */
    add $8, %r10
    inc %rbp
    cmp %rdi, %rbp
    jb .Lrow_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
