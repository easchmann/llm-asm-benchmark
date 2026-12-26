# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Arguments (System V AMD64 ABI):
#   rdi = nrows
#   rsi = ncols   (unused in computation)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [stack] y  -> 7th integer argument, passed on the stack at [rsp+8]
#   at function entry (above the return address).

    .text
    .globl spmv
    .type spmv,@function

spmv:
    # Save callee-saved registers we use
    pushq   %rbx
    pushq   %r13

    # y was at [rsp+8] before the two pushes; now rsp is 16 lower
    movq    24(%rsp), %r10     # r10 = y

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r11, %r11         # r11 = row index i, starts at 0

.Lrow_loop:
    cmpq    %rdi, %r11
    jge     .Ldone

    # load rowptr[i] and rowptr[i+1]
    movq    (%rdx,%r11,8), %rax     # rax = start = rowptr[i]
    movq    8(%rdx,%r11,8), %rbx    # rbx = end   = rowptr[i+1]

    vxorpd  %xmm0, %xmm0, %xmm0     # accumulator sum = 0.0

    cmpq    %rbx, %rax
    jge     .Lstore_y

.Lnnz_loop:
    movq    (%rcx,%rax,8), %r13     # r13 = col[k]
    vmovsd  (%r8,%rax,8), %xmm1     # xmm1 = val[k]
    vmovsd  (%r9,%r13,8), %xmm2     # xmm2 = x[col[k]]
    vfmadd231sd %xmm2, %xmm1, %xmm0 # xmm0 += val[k]*x[col[k]]

    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lnnz_loop

.Lstore_y:
    vmovsd  %xmm0, (%r10,%r11,8)

    incq    %r11
    jmp     .Lrow_loop

.Ldone:
    popq    %r13
    popq    %rbx
    ret

    .size spmv, .-spmv
