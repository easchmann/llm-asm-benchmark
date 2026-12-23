# spmv - sparse matrix-vector multiply, CSR format
# y = M * x
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 arguments:
#   rdi = nrows      rsi = ncols
#   rdx = rowptr     rcx = col
#   r8  = val        r9  = x
#   stack: y (8(%rsp) of caller)

    .text
    .globl spmv
    .type spmv, @function

spmv:
    push %rbx                       # save callee-saved registers
    push %r12
    push %r13

    # y is the first stack argument; after 3 pushes + return address:
    # y = 4*8(%rsp) = 32(%rsp)
    mov 32(%rsp), %rbx              # rbx = y

    .p2align 4
.Louter:
    mov (%rdx), %rax                # rax = rowptr[i]   (start of row)
    mov 8(%rdx), %r12              # r12 = rowptr[i+1] (end of row)
    add $8, %rdx                    # advance rowptr

    pxor %xmm0, %xmm0               # accumulator = 0.0

    cmp %r12, %rax
    jae .Lstore                     # empty row -> y[i] = 0

    .p2align 4
.Linner:
    mov (%rcx), %r13               # r13 = col[k]
    add $8, %rcx                    # advance col
    movsd (%r8,%rax,8), %xmm1       # xmm1 = val[k]
    mulsd (%r9,%r13,8), %xmm1       # xmm1 = val[k] * x[col[k]]
    addsd %xmm1, %xmm0              # acc += product
    inc %rax
    cmp %r12, %rax
    jb .Linner

.Lstore:
    movsd %xmm0, (%rbx)             # y[i] = acc
    add $8, %rbx                    # advance y
    dec %rdi
    jne .Louter

    pop %r13
    pop %r12
    pop %rbx
    ret

    .size spmv, .-spmv
