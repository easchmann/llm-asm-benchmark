#-----------------------------------------------------------------------------
# spmv.S -- CSR sparse matrix-vector multiply (y = A * x)
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V x86-64 argument passing:
#   rdi = nrows,  rsi = ncols (not needed to drive the traversal)
#   rdx = rowptr, rcx = col,  r8 = val,  r9 = x
#   y   = 7th argument  ->  8(%rsp) at function entry
#
# Traversal: for each row i, walk the entries k in [rowptr[i], rowptr[i+1])
# accumulating val[k] * x[col[k]] into y[i].  The col/val cursors advance
# monotonically across rows, so no extra indexing is needed.  Accumulation
# is done strictly in k order with SSE2 scalar double ops, matching a naive
# C reference bit-for-bit (empty rows produce +0.0).  Only integer and SSE2
# instructions are used; no calls are made; only caller-saved registers are
# touched, so no callee-saved state has to be saved.

    .text
    .globl  spmv
    .type   spmv, @function
    .p2align 4
spmv:
    endbr64
    mov     8(%rsp), %r10           # r10 = y (first argument on the stack)
    test    %rdi, %rdi
    je      .Ldone                  # nrows == 0 (spec says >= 1; harmless)

    # Advance the col/val cursors past any leading offset.
    # (rowptr[0] == 0 in canonical CSR, but do not rely on it.)
    mov     (%rdx), %rax
    lea     (%rcx,%rax,8), %rcx     # col += rowptr[0]
    lea     (%r8,%rax,8),  %r8      # val += rowptr[0]

    .p2align 4
.Lrow_loop:                         # here: rdx -> &rowptr[i], r10 -> &y[i]
    mov     8(%rdx), %rsi           # end   = rowptr[i+1]
    sub     (%rdx), %rsi            # count = end - rowptr[i]
    add     $8, %rdx                # rowptr cursor -> next row

    pxor    %xmm0, %xmm0            # sum = +0.0
    test    %rsi, %rsi
    je      .Lstore                 # no entries in this row

    .p2align 4
.Lelem_loop:                        # here: rcx -> col[k], r8 -> val[k]
    mov     (%rcx), %r11            # c = col[k]
    movsd   (%r8), %xmm1            # v = val[k]
    mulsd   (%r9,%r11,8), %xmm1     # v = val[k] * x[col[k]]
    add     $8, %rcx                # next column index
    add     $8, %r8                 # next value
    addsd   %xmm1, %xmm0            # sum += v
    dec     %rsi
    jne     .Lelem_loop

.Lstore:
    movsd   %xmm0, (%r10)           # y[i] = sum
    add     $8, %r10
    dec     %rdi
    jne     .Lrow_loop

.Ldone:
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
