# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product:
#   for i in [0, nrows):  y[i] = sum_k val[k] * x[col[k]]  for k in [rowptr[i], rowptr[i+1])
#
# System V AMD64 arguments:
#   rdi = nrows      rsi = ncols
#   rdx = rowptr     rcx = col
#   r8  = val        r9  = x
#   8(%rsp) = y      (first stack argument)
#
# Register usage:
#   rdi : rows remaining (loop counter)
#   rsi : y output pointer (ncols is not needed)
#   rdx : current position in rowptr (advanced 8 bytes per row)
#   rax : current nonzero index k
#   r11 : end index of current row (rowptr[i+1])
#   rbp : scratch (k+4 loop bound / column index)
#   ymm0/xmm0 : per-row accumulator
#   ymm1 : gathered x values / product
#   ymm2 : 4 column indices
#   ymm3 : all-ones gather mask
#
# Strategy per row: vectorized loop over groups of 4 nonzeros using AVX2
# gather (vgatherqpd with 64-bit indices), horizontal reduction, then a
# scalar tail loop for the remaining 1..3 nonzeros (handles empty rows too).

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    mov     8(%rsp), %rsi           /* rsi = y (ncols not needed) */
    vpcmpeqd %ymm3, %ymm3, %ymm3    /* ymm3 = all ones (gather mask) */

.Louter:
    mov     (%rdx), %rax            /* k   = rowptr[i]   */
    mov     8(%rdx), %r11           /* end = rowptr[i+1] */
    add     $8, %rdx                /* advance rowptr to next row */
    vpxor   %xmm0, %xmm0, %xmm0     /* accumulator = 0 (zero-extends to ymm0) */

    /* ---- vector body: 4 nonzeros at a time ---- */
.Lvec:
    lea     4(%rax), %rbp
    cmp     %r11, %rbp
    ja      .Lreduce                /* k+4 > end -> scalar tail */
    vmovdqu (%rcx,%rax,8), %ymm2    /* 4 column indices (long) */
    vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm1   /* ymm1 = x[col[k..k+3]] */
    vmulpd  (%r8,%rax,8), %ymm1, %ymm1       /* *= val[k..k+3] */
    vaddpd  %ymm1, %ymm0, %ymm0              /* acc += */
    mov     %rbp, %rax
    jmp     .Lvec

    /* ---- horizontal reduction of the 4 partial sums into xmm0 ---- */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = {a2, a3} */
    vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = {a0+a2, a1+a3} */
    vpunpckhqdq %xmm0, %xmm0, %xmm1 /* xmm1 = {a1+a3, a1+a3} */
    vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0 = (a0+a2) + (a1+a3) */

    /* ---- scalar tail: remaining nonzeros of the row ---- */
.Ltail:
    cmp     %r11, %rax
    jae     .Lstore                 /* k >= end -> row done */
    mov     (%rcx,%rax,8), %rbp     /* col[k] */
    vmovsd  (%r8,%rax,8), %xmm1     /* val[k] */
    vmulsd  (%r9,%rbp,8), %xmm1, %xmm1   /* val[k] * x[col[k]] */
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm0, (%rsi)           /* y[i] = s */
    add     $8, %rsi
    dec     %rdi
    jne     .Louter
    vzeroupper
    ret
    .size   spmv, .-spmv
