# spmv -- CSR sparse matrix-vector multiply
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# SysV: rdi=nrows  rsi=ncols  rdx=rowptr  rcx=col  r8=val  r9=x  56(%rsp)=y
# Implementation: per-row scalar dot product (SSE2), inner loop unrolled 4x
# with two independent accumulators.

    .text
    .globl spmv
    .type  spmv, @function
spmv:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov 56(%rsp), %r10         # r10 = y
    mov %rdx, %rbx             # rbx = rowptr (advancing pointer)
    # rcx = col base, r8 = val base, r9 = x, rdi = rows remaining

.Lrows:
    test %rdi, %rdi
    je .Ldone

    mov (%rbx), %rsi           # start = rowptr[i]
    mov 8(%rbx), %rax          # end   = rowptr[i+1]
    add $8, %rbx
    sub %rsi, %rax             # count = end - start
    lea (%r8,%rsi,8), %r12     # r12 = &val[start]
    lea (%rcx,%rsi,8), %r13    # r13 = &col[start]

    pxor %xmm0, %xmm0          # accumulator 0
    pxor %xmm3, %xmm3          # accumulator 1

    mov %rax, %rsi             # count for main loop counter
    mov %rax, %rdx
    and $3, %rdx               # remainder = count & 3
    shr $2, %rsi               # n4 = count / 4

    # handle remainder (0..3 elements) first
    test %rdx, %rdx
    je .Lmain4
.Ltail:
    mov (%r13), %rax           # col index
    movsd (%r12), %xmm1        # value
    mulsd (%r9,%rax,8), %xmm1  # value * x[col]
    addsd %xmm1, %xmm0
    add $8, %r13
    add $8, %r12
    dec %rdx
    jne .Ltail

    # main loop: 4 nonzeros per iteration
.Lmain4:
    test %rsi, %rsi
    je .Lstore
    neg %rsi                   # negative loop counter
.Lunroll:
    mov 0(%r13), %rdx          # col[0]
    mov 8(%r13), %rbp          # col[1]
    mov 16(%r13), %r14         # col[2]
    mov 24(%r13), %r15         # col[3]

    movsd 0(%r12), %xmm1
    mulsd (%r9,%rdx,8), %xmm1
    movsd 8(%r12), %xmm2
    mulsd (%r9,%rbp,8), %xmm2
    movsd 16(%r12), %xmm4
    mulsd (%r9,%r14,8), %xmm4
    movsd 24(%r12), %xmm5
    mulsd (%r9,%r15,8), %xmm5

    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm3
    addsd %xmm4, %xmm0
    addsd %xmm5, %xmm3

    add $32, %r12
    add $32, %r13
    inc %rsi
    jne .Lunroll

    addsd %xmm3, %xmm0         # merge accumulators
.Lstore:
    movsd %xmm0, (%r10)        # y[i] = sum
    add $8, %r10
    dec %rdi
    jne .Lrows

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size spmv, .-spmv
