# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x,
#                 y = 7th arg on the stack at 8(%rsp) on entry.
#
# Scalar CSR sparse matrix-vector product (VEX-encoded SSE2 scalar doubles).

    .text
    .globl spmv
spmv:
    # y (7th argument) is on the stack above the return address
    mov 8(%rsp), %r10

.Lrow_loop:
    test %rdi, %rdi             # any rows left?
    je .Ldone

    # k = rowptr[i], end = rowptr[i+1]
    mov (%rdx), %rax            # rax = k
    mov 8(%rdx), %rsi           # rsi = end (rowptr has nrows+1 entries, so this is valid)

    # sum = 0.0
    vxorpd %xmm0, %xmm0, %xmm0

    cmp %rsi, %rax
    jae .Lstore                 # empty row: skip inner loop

.Linner:
    mov (%rcx,%rax,8), %r11     # r11 = col[k]
    vmovsd (%r8,%rax,8), %xmm1  # xmm1 = val[k]
    vmulsd (%r9,%r11,8), %xmm1, %xmm1   # xmm1 = val[k] * x[col[k]]
    vaddsd %xmm1, %xmm0, %xmm0  # sum += ...
    inc %rax                    # k++
    cmp %rsi, %rax
    jb .Linner

.Lstore:
    vmovsd %xmm0, (%r10)        # y[i] = sum (always stored; y initially undefined)

    add $8, %rdx                # advance to rowptr[i+1]
    add $8, %r10                # advance to y[i+1]
    dec %rdi                    # one row less remaining
    jmp .Lrow_loop

.Ldone:
    ret
