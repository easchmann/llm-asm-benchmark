# ---------------------------------------------------------------------------
# spmv: y = A * x for a double-precision matrix in CSR format.
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y);
#
# System V AMD64 argument registers:
#   rdi = nrows   rsi = ncols   rdx = rowptr   rcx = col
#   r8  = val     r9  = x       [rsp+8] = y (7th argument)
#
# Per row:  y[i] = sum_{k in [rowptr[i], rowptr[i+1])} val[k] * x[col[k]]
#
# Register usage (all caller-saved, no frame needed):
#   rdi = one-past-last entry of rowptr (loop bound for rows)
#   rsi = current row limit (rowptr[i+1] - 1)
#   rdx = running pointer into rowptr
#   rcx = col, r8 = val, r9 = x, r10 = k (nonzero index), r11 = y
#   rax = scratch (column index / end), xmm0/xmm1 = accumulators, xmm2/xmm3 temps
# ---------------------------------------------------------------------------
    .text
    .p2align 4
    .globl spmv
    .type  spmv, @function
spmv:
    mov    8(%rsp), %r11              # r11 = y (first stack argument)

    lea    (%rdx,%rdi,8), %rdi        # rdi = rowptr + nrows*8 (end of row entries)

    .p2align 4
.Lrow:                                 # ---- per-row loop ----
    mov    (%rdx), %r10               # r10 = k   = rowptr[i]
    mov    8(%rdx), %rsi              # rsi = end = rowptr[i+1]
    add    $8, %rdx                   # advance row pointer by one entry
    pxor   %xmm0, %xmm0               # even-index partial sum = 0
    pxor   %xmm1, %xmm1               # odd-index  partial sum = 0
    dec    %rsi                       # rsi = limit = end - 1
    cmp    %rsi, %r10
    jae    .Ltail                     # row has 0 or 1 nonzero

    .p2align 4
.Lpair:                                # ---- inner loop, two nonzeros per iteration ----
    mov    (%rcx,%r10,8), %rax        # c0 = col[k]
    movsd  (%r8,%r10,8), %xmm2        # val[k]
    mulsd  (%r9,%rax,8), %xmm2        # val[k] * x[c0]
    mov    8(%rcx,%r10,8), %rax       # c1 = col[k+1]
    movsd  8(%r8,%r10,8), %xmm3       # val[k+1]
    mulsd  (%r9,%rax,8), %xmm3        # val[k+1] * x[c1]
    addsd  %xmm2, %xmm0               # acc_even += val[k]   * x[col[k]]
    addsd  %xmm3, %xmm1               # acc_odd  += val[k+1] * x[col[k+1]]
    add    $2, %r10
    cmp    %rsi, %r10                 # while (k < end-1)
    jb     .Lpair

.Ltail:                                # ---- at most one nonzero left ----
    lea    1(%rsi), %rax              # end = limit + 1
    cmp    %rax, %r10
    jae    .Lstore                    # nothing left in this row
    mov    (%rcx,%r10,8), %rax        # c = col[k]
    movsd  (%r8,%r10,8), %xmm2        # val[k]
    mulsd  (%r9,%rax,8), %xmm2        # val[k] * x[c]
    addsd  %xmm2, %xmm1

.Lstore:
    addsd  %xmm1, %xmm0               # s = acc_even + acc_odd (acc_odd is 0 for empty rows)
    movsd  %xmm0, (%r11)              # y[i] = s
    add    $8, %r11                   # advance y
    cmp    %rdi, %rdx                 # all rows processed?
    jb     .Lrow
    ret

    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
