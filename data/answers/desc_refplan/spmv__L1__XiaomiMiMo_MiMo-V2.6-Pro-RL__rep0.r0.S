# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product:
#   for i in [0, nrows):  y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
#
# System V AMD64:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x,
#   y  = 8(%rsp)   (7th argument; rsp is never modified here)
#
# Registers used:
#   rax = k (current nonzero index), rsi = end index rowptr[i+1], r11 = col[k],
#   r10 = &y[i], rdx = &rowptr[i], xmm0 = running sum, xmm1 = temp.

        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        movq    8(%rsp), %r10           # r10 = y

        testq   %rdi, %rdi              # nrows >= 1 per contract, but be safe
        jle     .Ldone

.Lrow:
        movq    (%rdx), %rax            # rax = k = rowptr[i]
        movq    8(%rdx), %rsi           # rsi = rowptr[i+1]
        vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0.0 (also covers empty rows)

        cmpq    %rsi, %rax
        jge     .Lstore                 # empty row -> y[i] = 0.0

        .p2align 4
.Lnnz:
        movq    (%rcx,%rax,8), %r11     # r11 = col[k]
        vmovsd  (%r8,%rax,8), %xmm1     # xmm1 = val[k]
        vmulsd  (%r9,%r11,8), %xmm1, %xmm1   # xmm1 = val[k] * x[col[k]]
        vaddsd  %xmm1, %xmm0, %xmm0     # sum += ...
        addq    $1, %rax                # k++
        cmpq    %rsi, %rax
        jl      .Lnnz

.Lstore:
        vmovsd  %xmm0, (%r10)           # y[i] = sum
        addq    $8, %rdx                # rowptr[i] -> rowptr[i+1]
        addq    $8, %r10                # y[i]   -> y[i+1]
        subq    $1, %rdi                # remaining rows
        jg      .Lrow

.Ldone:
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
