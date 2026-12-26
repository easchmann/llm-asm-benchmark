# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# rdi = nrows
# rsi = ncols (unused in computation)
# rdx = rowptr
# rcx = col
# r8  = val
# r9  = x
# [rsp+8] (after entry, before any push) = y  -- 7th integer arg passed on stack
#
# System V AMD64: 6 integer args in regs, 7th on stack at [rsp+8] on entry.

    .globl spmv
    .text
    .type spmv, @function

spmv:
    # Save callee-saved registers we use
    pushq %r12
    pushq %r13

    # Load 7th argument (y) from stack.
    # On entry [rsp+8] held y. After two pushes, rsp decreased by 16,
    # so now y is at [rsp+8+16] = [rsp+24].
    movq 24(%rsp), %r10        # r10 = y

    testq %rdi, %rdi
    jle   .Ldone

    xorq  %rax, %rax          # rax = i = 0

    # rdx = rowptr, rcx = col, r8 = val, r9 = x, r10 = y, rdi = nrows

.Lrow_loop:
    movq  (%rdx,%rax,8), %r11     # r11 = rowptr[i]
    movq  8(%rdx,%rax,8), %r12    # r12 = rowptr[i+1]

    vxorpd %xmm0, %xmm0, %xmm0    # sum accumulator (scalar double)

    cmpq  %r12, %r11
    jge   .Lstore

.Lnnz_loop:
    movq  (%rcx,%r11,8), %r13     # r13 = col[k]
    vmovsd (%r8,%r11,8), %xmm1    # xmm1 = val[k]
    vmovsd (%r9,%r13,8), %xmm2    # xmm2 = x[col[k]]
    vfmadd231sd %xmm2, %xmm1, %xmm0  # xmm0 += xmm1*xmm2

    incq  %r11
    cmpq  %r12, %r11
    jl    .Lnnz_loop

.Lstore:
    vmovsd %xmm0, (%r10,%rax,8)

    incq  %rax
    cmpq  %rdi, %rax
    jl    .Lrow_loop

.Ldone:
    popq  %r13
    popq  %r12
    ret

    .size spmv, .-spmv
