#
#   void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#             const double *val, const double *x, double *y);
#
# System V AMD64 arguments:
#   rdi = nrows   rsi = ncols   rdx = rowptr   rcx = col
#   r8  = val     r9  = x       8(%rsp) = y    (on entry)
#
# Computes, for every row i,
#   y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
#
# Implementation notes
# --------------------
# * One accumulator, strictly increasing k, separate mul and add (no FMA):
#   the result is bit-for-bit identical to the reference C loop.
# * AVX2 gathers are deliberately **not** used: vgatherqpd costs several
#   cycles per element on current x86-64 cores whereas a plain scalar load
#   is one element per load port.  The real cost of CSR SpMV is the
#   irregular access to x, so x[col[k+16]] is prefetched in advance.
#   The prefetch read (col[k+16]) is only issued while
#   k+16 < rowptr[i+1] <= rowptr[nrows] = nnz, hence it can never read out
#   of the col/val/x arrays.
#

        .text

        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %rsi           # y (7th argument)
        pushq   %r12                    # callee-saved scratch

        testq   %rdi, %rdi              # nrows >= 1 is guaranteed,
        jle     .Lexit                  # but stay safe anyway

# ---------------------- outer loop over the rows ----------------------
.Lrow:
        movq    (%rdx), %r10            # k  = rowptr[i]
        movq    8(%rdx), %r11           # ke = rowptr[i+1]
        addq    $8, %rdx                # rowptr++   (next row)
        xorps   %xmm0, %xmm0            # s = 0.0
        cmpq    %r11, %r10
        jge     .Lstore                 # empty row: y[i] = 0

        # Prefetching is possible only for the leading part of the row,
        # where col[k+16] is still inside the matrix.
        movq    %r11, %rax
        subq    $16, %rax               # horizon = ke - 16
        cmpq    %rax, %r10
        jge     .Ltail                  # row <= 16 entries: no prefetch

        .p2align 4
.Lpf:
        movq    128(%rcx,%r10,8), %r12  # col[k+16]
        prefetcht0 (%r9,%r12,8)         # fetch x[col[k+16]] early
        movq    (%rcx,%r10,8), %r12     # col[k]
        movsd   (%r8,%r10,8), %xmm1     # val[k]
        mulsd   (%r9,%r12,8), %xmm1     # val[k] * x[col[k]]
        addsd   %xmm1, %xmm0            # s += ...
        incq    %r10
        cmpq    %rax, %r10
        jl      .Lpf

# ---------------------- remainder of the row -------------------------
        .p2align 4
.Ltail:
        cmpq    %r11, %r10
        jge     .Lstore
.Ltail_loop:
        movq    (%rcx,%r10,8), %r12     # col[k]
        movsd   (%r8,%r10,8), %xmm1     # val[k]
        mulsd   (%r9,%r12,8), %xmm1     # val[k] * x[col[k]]
        addsd   %xmm1, %xmm0            # s += ...
        incq    %r10
        cmpq    %r11, %r10
        jl      .Ltail_loop

# ---------------------- store the row result -------------------------
.Lstore:
        movsd   %xmm0, (%rsi)           # y[i] = s
        addq    $8, %rsi                # y++
        decq    %rdi                    # next row
        jne     .Lrow

.Lexit:
        popq    %r12
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
