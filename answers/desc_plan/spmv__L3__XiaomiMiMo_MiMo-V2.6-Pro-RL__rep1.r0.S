/*
 * spmv — CSR sparse matrix-vector product.
 *
 *   void spmv(long nrows, long ncols,
 *             const long *rowptr, const long *col, const double *val,
 *             const double *x, double *y)
 *
 * Register map (System V AMD64):
 *   %rdi  rows_left          %rcx  col base (constant)
 *   %rsi  running &y[i]      %r8   val base (constant)
 *   %rdx  running &rowptr[i] %r9   x base   (constant)
 *   %rax  j (element index)  %r10  nleft (elements left in this row)
 *   %r11  scratch (column index)
 *   8(%rsp) y base (7th argument)
 *
 * Vector body: 4 nonzeros per tile, vgatherqpd into x[col[j..j+3]].
 * Scalar tail: 0..3 leftovers per row.
 * No callee-saved registers, no stack frame, no calls.
 *
 * Note on the AVX2 gather mask: vgatherqpd zeroes the mask bits of the
 * lanes it gathers (here: all 4), so the mask register has to be
 * re-filled before *every* gather, not once per row.
 */

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %rsi           /* y (ncols is not needed after entry) */

.Lrow:
        movq    (%rdx), %rax            /* start = rowptr[i]   (j = start) */
        addq    $8, %rdx                /* &rowptr[i] -> &rowptr[i+1] */
        movq    (%rdx), %r10            /* end   = rowptr[i+1] */
        subq    %rax, %r10              /* nleft = end - start */

        vxorpd  %ymm0, %ymm0, %ymm0     /* row accumulators: 0.0 */
        vxorpd  %xmm5, %xmm5, %xmm5

/* ---- vector body: 4 nonzeros per iteration ---------------------------- */
.Lvec:
        cmpq    $4, %r10
        jb      .Ltail
        vpcmpeqd %ymm4, %ymm4, %ymm4    /* gather mask = all ones (each time) */
        vmovdqu (%rcx,%rax,8), %ymm3    /* 4 column indices (long) */
        vgatherqpd %ymm4, (%r9,%ymm3,8), %ymm2   /* 4 x[col[j+l]] */
        vmovupd (%r8,%rax,8), %ymm1     /* 4 stored values */
        vmulpd  %ymm1, %ymm2, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rax
        subq    $4, %r10
        jmp     .Lvec

/* ---- scalar tail: 0..3 leftovers ------------------------------------- */
.Ltail:
        testq   %r10, %r10
        jz      .Lstore
.Ltloop:
        movq    (%rcx,%rax,8), %r11     /* k = col[j] */
        vmovsd  (%r8,%rax,8), %xmm6     /* val[j] */
        vmulsd  (%r9,%r11,8), %xmm6, %xmm6   /* * x[k] */
        vaddsd  %xmm6, %xmm5, %xmm5
        addq    $1, %rax
        subq    $1, %r10
        jnz     .Ltloop

/* ---- reduction + store of y[i] --------------------------------------- */
.Lstore:
        vextractf128 $1, %ymm0, %xmm1   /* lanes 2..3 */
        vaddpd  %xmm1, %xmm0, %xmm0     /* [s0+s2, s1+s3] */
        vaddsd  %xmm5, %xmm0, %xmm0     /* fold in tail sum */
        vpermilpd $1, %xmm0, %xmm1      /* lane1 -> lane0 */
        vaddsd  %xmm1, %xmm0, %xmm0     /* full horizontal sum */
        vmovsd  %xmm0, (%rsi)           /* y[i] = ... */
        addq    $8, %rsi
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        ret
        .size   spmv, .-spmv
