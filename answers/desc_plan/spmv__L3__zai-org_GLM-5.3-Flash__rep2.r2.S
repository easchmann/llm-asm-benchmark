/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * CSR sparse matrix-vector multiply, AVX2.
 *
 * Entry state (System V):
 *   rdi = nrows
 *   rsi = ncols          (not needed; bounds come from the CSR arrays)
 *   rdx = rowptr
 *   rcx = col
 *   r8  = val
 *   r9  = x
 *   y   = 7th argument at 8(%rsp)
 *
 * Internal assignment (all caller-saved, no stack frame):
 *   rsi = row counter (counts down)
 *   rdi = y write pointer
 *   rdx = pointer to rowptr[i], advanced by 8 per row
 *   rcx/r8/r9 = col/val/x base pointers (constant)
 *   r10 = byte offset of the current row's nonzeros within col/val
 *   r11 = index scratch, rax = per-row nonzero count
 *   ymm3 = row accumulator (4 partial sums), xmm4 = scalar tail sum
 *   ymm0 = index vector, ymm1 = 4 vals, ymm2 = gathered x + product scratch
 *   ymm5 = all-active gather mask, ymm6 = gather destination
 *          (kept DISTINCT: with x86-64 gather instructions the index,
 *           mask and destination registers must all be different, else #UD)
 */
    .text
    .p2align 4
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    %rdi, %rsi              /* row counter = nrows */
    movq    8(%rsp), %rdi           /* y output pointer */

    /* Build the all-active gather mask once: 0==0 is true for every lane. */
    vxorpd  %ymm5, %ymm5, %ymm5
    vcmpeqpd %ymm5, %ymm5, %ymm5    /* ymm5 = all 1s */

.Lrow:
    movq    (%rdx), %r10            /* s = rowptr[i] */
    addq    $8, %rdx                /* rdx -> rowptr[i+1] */
    movq    (%rdx), %rax            /* e = rowptr[i+1] (in bounds: nrows+1 entries) */
    subq    %r10, %rax              /* rax = number of nonzeros in row i */
    shlq    $3, %r10                /* r10 = byte offset of row data in col/val */
    testq   %rax, %rax
    je      .Lempty

    vxorpd  %ymm3, %ymm3, %ymm3     /* vector accumulator: 4 partial sums */
    vxorpd  %xmm4, %xmm4, %xmm4     /* scalar accumulator for the tail */

.Lvloop:
    cmpq    $4, %rax
    jl      .Ltail
    vmovdqu (%rcx,%r10), %ymm0      /* 4 contiguous column indices */
    vgatherqpd %ymm6, (%r9,%ymm0,8), %ymm5 /* ymm6[k] = x[col[k]] (dest/index/mask distinct) */
    vmovupd (%r8,%r10), %ymm1       /* 4 contiguous values */
    vmulpd  %ymm1, %ymm6, %ymm2     /* val[k] * x[col[k]] */
    vaddpd  %ymm2, %ymm3, %ymm3     /* accumulate */
    addq    $32, %r10
    subq    $4, %rax
    jmp     .Lvloop

.Ltail:                             /* rax = 1..3 elements remain */
    movq    (%rcx,%r10), %r11       /* one column index */
    vmovsd  (%r8,%r10), %xmm0       /* one value */
    vmulsd  (%r9,%r11,8), %xmm0, %xmm0  /* val * x[index] */
    vaddsd  %xmm0, %xmm4, %xmm4
    addq    $8, %r10
    subq    $1, %rax
    jne     .Ltail

.Lstore:
    /* horizontal reduction of the 4 partial sums plus the tail sum */
    vextractf128 $1, %ymm3, %xmm0   /* (p2, p3) */
    vaddpd  %xmm3, %xmm0, %xmm0     /* (p0+p2, p1+p3) */
    vhaddpd %xmm0, %xmm0, %xmm0     /* low lane = p0+p1+p2+p3 */
    vaddsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi)
    addq    $8, %rdi
    subq    $1, %rsi
    jne     .Lrow
    vzeroupper
    ret

.Lempty:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)           /* empty row -> y[i] = 0.0 */
    addq    $8, %rdi
    subq    $1, %rsi
    jne     .Lrow
    vzeroupper
    ret
    .size   spmv, .-spmv
