/* spmv: CSR sparse matrix times dense vector.
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V ABI:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8 = val, r9 = x, [rsp+8] = y
 *
 * Register use inside:
 *   rdi = nrows (loop bound), rsi = k (nonzero index; ncols is unused),
 *   rdx = rowptr, rcx = col, r8 = val, r9 = x (gather base),
 *   r10 = y, rax = i (row), r11 = end = rowptr[i+1],
 *   rbx = vector limit (end-4), then col[k] in the scalar tail.
 *   ymm0 = accumulator, ymm1 = val/product, ymm2 = col indices,
 *   ymm3 = gather mask, ymm5 = gathered x values.
 *
 * AVX2: 4 doubles/iteration via vgatherqpd; scalar loop for the 0-3
 * remaining entries of each row.
 */

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %r10           /* r10 = y (before push changes rsp) */
    pushq   %rbx                    /* only callee-saved register used  */

    xorl    %eax, %eax              /* i = 0 */
    testq   %rdi, %rdi
    jle     .Ldone

    .p2align 4
.Lrow:
    movq    (%rdx,%rax,8), %rsi     /* k   = rowptr[i]   */
    movq    8(%rdx,%rax,8), %r11    /* end = rowptr[i+1] */
    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator = 0  */
    leaq    -4(%r11), %rbx          /* vector limit = end - 4 */

    /* vector loop: while (k <= end - 4) */
    cmpq    %rbx, %rsi
    jg      .Lreduce
    .p2align 4
.Lvec:
    vmovdqu (%rcx,%rsi,8), %ymm2            /* col[k..k+3]      */
    vpcmpeqd %ymm3, %ymm3, %ymm3            /* all-ones mask    */
    vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm5  /* x[col[k..k+3]]   */
    vmovupd (%r8,%rsi,8), %ymm1             /* val[k..k+3]      */
    vmulpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rsi
    cmpq    %rbx, %rsi
    jle     .Lvec

.Lreduce:
    /* horizontal sum of ymm0 into low qword of xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* scalar tail: while (k < end) */
    cmpq    %r11, %rsi
    jge     .Lstore
    .p2align 4
.Ltail:
    movq    (%rcx,%rsi,8), %rbx     /* col[k] */
    vmovsd  (%r9,%rbx,8), %xmm1     /* x[col[k]] */
    vmovsd  (%r8,%rsi,8), %xmm2     /* val[k] */
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rsi
    cmpq    %r11, %rsi
    jl      .Ltail

.Lstore:
    vmovsd  %xmm0, (%r10,%rax,8)    /* y[i] = row sum */
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
