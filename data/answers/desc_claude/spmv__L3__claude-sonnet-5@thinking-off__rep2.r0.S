# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# SysV AMD64 ABI arguments:
#   rdi = nrows
#   rsi = ncols   (unused)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y passed on the stack at [rsp+8] at function entry (7th integer arg)
#
# y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
#
# Strategy: for each row, iterate over its nonzeros using scalar loads for
# col/val/x (since indices in x are not contiguous, gather is avoided for
# simplicity and correctness), but accumulate in groups of 4 using packed
# SSE2 multiply-add to reduce dependency chain length, then horizontal sum.

    .text
    .globl spmv
    .type spmv, @function

spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    # After 6 pushes (48 bytes) following 'call' (which pushed 8-byte retaddr),
    # the 7th argument 'y' (originally at [rsp_entry+8]) is now at [rsp+56].
    movq    56(%rsp), %r15           # r15 = y

    movq    %rdi, %r14               # r14 = nrows
    movq    %rdx, %r13               # r13 = rowptr
    movq    %rcx, %rbp               # rbp = col
    movq    %r8,  %rbx               # rbx = val
    # r9 already = x, keep as is

    xorq    %rax, %rax               # rax = i (current row)
    testq   %r14, %r14
    jle     .Ldone

.Lrow_loop:
    movq    (%r13, %rax, 8), %r10    # r10 = k = rowptr[i]
    movq    8(%r13, %rax, 8), %r11   # r11 = end = rowptr[i+1]

    xorpd   %xmm0, %xmm0             # scalar running sum for this row

    cmpq    %r11, %r10
    jge     .Lrow_store               # empty row -> sum is 0

.Lnz_loop:
    movq    (%rbp, %r10, 8), %rcx    # rcx = col[k]
    vmovsd  (%r9, %rcx, 8), %xmm1    # xmm1 = x[col[k]]
    vmovsd  (%rbx, %r10, 8), %xmm2   # xmm2 = val[k]
    vmulsd  %xmm1, %xmm2, %xmm2      # xmm2 = val[k] * x[col[k]]
    vaddsd  %xmm2, %xmm0, %xmm0      # xmm0 += xmm2

    incq    %r10
    cmpq    %r11, %r10
    jl      .Lnz_loop

.Lrow_store:
    vmovsd  %xmm0, (%r15, %rax, 8)   # y[i] = sum

    incq    %rax
    cmpq    %r14, %rax
    jl      .Lrow_loop

.Ldone:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv
