# ------------------------------------------------------------------------------
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix - dense vector product:
#   for each row i:
#       y[i] = sum over k in [rowptr[i], rowptr[i+1]) of val[k] * x[col[k]]
#
# x86-64 Linux, System V AMD64 ABI, GNU assembler, AT&T syntax.
# Uses only SSE2 scalar double instructions.
#
# Register allocation (System V inputs):
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8 = val, r9 = x, [rsp+8] = y (first stack argument)
#
# Callee-saved registers used:
#   rbx  = y (advanced one row at a time)
#   rbp  = row index i
#   r12  = nrows
#   r13  = rowptr
#   r14  = col (base pointer)
#   r15  = val (base pointer)
#
# Caller-saved scratch:
#   rax  = col index of current nonzero
#   rsi  = remaining nonzero count for current row
#   rcx  = running pointer into col
#   rdx  = running pointer into val
#   rdi  = scratch (second col index when unrolling by 2)
#   xmm0 = primary accumulator for current row
#   xmm3 = secondary accumulator (broken dependency, merged at the end)
#   xmm1, xmm2 = temporaries
# ------------------------------------------------------------------------------

    .text
    .globl spmv
    .type spmv, @function
    .p2align 4
spmv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # r12 = nrows
    movq    %rdx, %r13              # r13 = rowptr
    movq    %rcx, %r14              # r14 = col
    movq    %r8,  %r15              # r15 = val
    movq    56(%rsp), %rbx          # rbx = y  (entry: 8(retaddr)+6*8 = 56)
                                    # (rsi = ncols is not needed again)

    xorl    %ebp, %ebp              # i = 0
    testq   %r12, %r12
    je      .Ldone                  # nrows >= 1 always, but be safe

    .p2align 4
.Lrow:
    movq    (%r13,%rbp,8), %rax     # rax = rowptr[i]     (start index)
    movq    8(%r13,%rbp,8), %rsi    # rsi = rowptr[i+1]   (one-past-end index)
    subq    %rax, %rsi              # rsi = number of nonzeros in this row
    leaq    (%r14,%rax,8), %rcx     # rcx = &col[start]
    leaq    (%r15,%rax,8), %rdx     # rdx = &val[start]

    pxor    %xmm0, %xmm0            # acc  = 0.0
    pxor    %xmm3, %xmm3            # acc2 = 0.0

    testq   %rsi, %rsi
    jle     .Lstore                 # empty row: y[i] = 0.0

    .p2align 4
.Lk:                                # main loop, two nonzeros per iteration
    cmpq    $2, %rsi
    jl      .Lone

    movq    (%rcx), %rax            # col[k]
    movq    8(%rcx), %rdi           # col[k+1]
    movsd   (%r9,%rax,8), %xmm1     # x[col[k]]
    movsd   (%r9,%rdi,8), %xmm2     # x[col[k+1]]
    mulsd   (%rdx), %xmm1           # x[col[k]]   * val[k]
    mulsd   8(%rdx), %xmm2          # x[col[k+1]] * val[k+1]
    addsd   %xmm1, %xmm0            # acc  += prod0
    addsd   %xmm2, %xmm3            # acc2 += prod1
    addq    $16, %rcx
    addq    $16, %rdx
    subq    $2, %rsi
    jne     .Lk

    addsd   %xmm3, %xmm0            # merge the two accumulators
    jmp     .Lstore

.Lone:                              # odd leftover: one nonzero
    testq   %rsi, %rsi
    je      .Lstore
    movq    (%rcx), %rax            # col[k]
    movsd   (%r9,%rax,8), %xmm1     # x[col[k]]
    mulsd   (%rdx), %xmm1           # * val[k]
    addsd   %xmm1, %xmm0            # acc += prod

.Lstore:
    movsd   %xmm0, (%rbx)           # y[i] = acc
    addq    $8, %rbx                # next output element

    incq    %rbp                    # i++
    cmpq    %r12, %rbp
    jl      .Lrow

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
