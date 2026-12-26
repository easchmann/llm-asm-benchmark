    .text
    .globl  spmv
    .type   spmv, @function

/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
 * r8 = val, r9 = x, 8(%rsp) = y on entry.
 *
 * y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 */
spmv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          /* r10 = y (48 bytes pushed + 8 ret addr) */

    testq   %rdi, %rdi
    jle     .Lexit

    xorq    %r11, %r11              /* i = 0 */
    movq    (%rdx), %r12            /* start = rowptr[0] */

.Lrow_loop:
    movq    8(%rdx,%r11,8), %r13    /* end = rowptr[i+1] */
    vxorpd  %xmm0, %xmm0, %xmm0     /* scalar accumulator = 0.0 */
    movq    %r12, %rbx              /* k = start */

    movq    %r13, %r14
    subq    %rbx, %r14              /* nnz in row */
    cmpq    $4, %r14
    jl      .Lscalar_tail

    /* ---- vectorized part: 4 nonzeros per iteration ---- */
    vxorpd  %ymm5, %ymm5, %ymm5     /* vector accumulator */
    movq    %r13, %r15
    subq    $3, %r15                /* loop while k < end-3 */

.Lvec_loop:
    vmovdqu (%rcx,%rbx,8),  %ymm1   /* col[k..k+3] (64-bit indices) */
    vpcmpeqq %ymm3, %ymm3, %ymm3    /* all-ones gather mask */
    vxorpd  %ymm2, %ymm2, %ymm2     /* gather destination */
    vgatherqpd %ymm3, (%r9,%ymm1,8), %ymm2   /* x[col[k..k+3]] */
    vmulpd  (%r8,%rbx,8), %ymm2, %ymm2       /* * val[k..k+3] */
    vaddpd  %ymm2, %ymm5, %ymm5

    addq    $4, %rbx
    cmpq    %r15, %rbx
    jl      .Lvec_loop

    /* horizontal reduction of ymm5 -> xmm0 */
    vextractf128 $1, %ymm5, %xmm1
    vaddpd  %xmm1, %xmm5, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_tail:
    cmpq    %r13, %rbx
    jge     .Lrow_store

.Lscalar_loop:
    movq    (%rcx,%rbx,8), %rbp     /* c = col[k] */
    vmovsd  (%r9,%rbp,8), %xmm1     /* x[c] */
    vmulsd  (%r8,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rbx
    cmpq    %r13, %rbx
    jl      .Lscalar_loop

.Lrow_store:
    vmovsd  %xmm0, (%r10,%r11,8)
    movq    %r13, %r12              /* next row starts where this one ended */
    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Lrow_loop

    vzeroupper
.Lexit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
