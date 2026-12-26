/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * System V AMD64 entry state:
 *   rdi = nrows,  rsi = ncols (unused), rdx = rowptr, rcx = col,
 *   r8  = val,    r9  = x,  8(%rsp) = y
 *
 * Only caller-saved registers are used (rax, rcx, rdx, rsi, rdi,
 * r8, r9, r10, r11 and xmm/ymm), so no registers are saved and no
 * stack storage is needed: the 7th argument stays at 8(%rsp).
 *
 * Register map inside the loops:
 *   rdi  = rows remaining (countdown exactly nrows times)
 *   rdx  = running pointer into rowptr (points at rowptr[i])
 *   rax  = current nonzero index k (absolute, into col/val)
 *   r11  = nonzeros left in the current row
 *   rsi  = scratch (column index col[k])
 *   r10  = running pointer into y
 *   ymm0/ymm1 = 4-wide vector accumulators
 */

        .text
        .globl  spmv
        .type   spmv, @function

        /* fourgroup acc:
         *   acc += [ val[k]*x[col[k]], val[k+1]*x[col[k+1]],
         *            val[k+2]*x[col[k+2]], val[k+3]*x[col[k+3]] ]
         * clobbers: rsi, xmm4, xmm5, xmm6, ymm4, ymm5
         */
        .macro  fourgroup  acc
        movq    (%rcx,%rax,8), %rsi             /* col[k] */
        vmovsd  (%r9,%rsi,8), %xmm4             /* x[col[k]] */
        movq    8(%rcx,%rax,8), %rsi            /* col[k+1] */
        vmovsd  (%r9,%rsi,8), %xmm5             /* x[col[k+1]] */
        vunpcklpd %xmm5, %xmm4, %xmm4           /* [x0, x1] */
        movq    16(%rcx,%rax,8), %rsi           /* col[k+2] */
        vmovsd  (%r9,%rsi,8), %xmm5             /* x[col[k+2]] */
        movq    24(%rcx,%rax,8), %rsi           /* col[k+3] */
        vmovsd  (%r9,%rsi,8), %xmm6             /* x[col[k+3]] */
        vunpcklpd %xmm6, %xmm5, %xmm5           /* [x2, x3] */
        vinsertf128 $1, %xmm5, %ymm4, %ymm4     /* [x0, x1, x2, x3] */
        vmulpd  (%r8,%rax,8), %ymm4, %ymm4      /* * val[k..k+3] */
        vaddpd  %ymm4, \acc, \acc
        .endm

spmv:
        movq    8(%rsp), %r10                   /* r10 = y */

        .p2align 4
.Lrow:
        movq    (%rdx), %rax                    /* k      = rowptr[i]   */
        movq    8(%rdx), %r11                   /* k_end  = rowptr[i+1] */
        addq    $8, %rdx                        /* -> rowptr[i+1]       */
        subq    %rax, %r11                      /* nnz of this row      */

        vxorpd  %ymm0, %ymm0, %ymm0             /* accumulators = 0.0   */
        vxorpd  %ymm1, %ymm1, %ymm1

        /* 8-wide unrolled loop: two independent 4-wide accumulations */
        cmpq    $8, %r11
        jl      .Llt8
        .p2align 4
.Lv8:
        fourgroup %ymm0
        addq    $4, %rax
        fourgroup %ymm1
        addq    $4, %rax
        addq    $-8, %r11
        cmpq    $8, %r11
        jge     .Lv8

.Llt8:
        /* one more group of four, if present */
        cmpq    $4, %r11
        jl      .Lreduce
        fourgroup %ymm0
        addq    $4, %rax
        addq    $-4, %r11

.Lreduce:
        /* ymm0 + ymm1 -> xmm1.lane0 = full vector sum */
        vaddpd  %ymm1, %ymm0, %ymm1
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm1

        /* scalar tail: 0..3 remaining nonzeros, in index order */
        testq   %r11, %r11
        jle     .Lstore
.Ltail:
        movq    (%rcx,%rax,8), %rsi             /* col[k]     */
        vmovsd  (%r8,%rax,8), %xmm2             /* val[k]     */
        vmulsd  (%r9,%rsi,8), %xmm2, %xmm2      /* *= x[col[k]] */
        vaddsd  %xmm2, %xmm1, %xmm1
        incq    %rax
        decq    %r11
        jg      .Ltail

.Lstore:
        vmovsd  %xmm1, (%r10)                   /* y[i] = sum (+0.0 when empty) */
        addq    $8, %r10
        decq    %rdi
        jne     .Lrow

        vzeroupper
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
