# spmv: y = A * x, where A is given in CSR format.
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Calling convention (SysV AMD64):
#   rdi = nrows
#   rsi = ncols      (unused by the computation itself)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y (7th arg) passed on the stack

    .text
    .globl spmv
    .type spmv, @function
spmv:
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    # After 4 pushes (32 bytes), the 7th argument (y), which was at
    # 8(%rsp) on entry, is now at 40(%rsp).
    movq    40(%rsp), %rbp        # rbp = y

    xorq    %rax, %rax            # rax = i = 0

.Lrowloop:
    cmpq    %rdi, %rax
    jge     .Ldone

    movq    (%rdx,%rax,8), %r12   # r12 = rowptr[i]   (start)
    movq    8(%rdx,%rax,8), %r13  # r13 = rowptr[i+1] (end)

    vxorpd  %xmm0, %xmm0, %xmm0   # xmm0 = s = 0.0

.Linner:
    cmpq    %r13, %r12
    jge     .Linnerdone

    movq    (%rcx,%r12,8), %r14   # r14 = col[k]
    vmovsd  (%r9,%r14,8), %xmm1   # xmm1 = x[col[k]]
    vmulsd  (%r8,%r12,8), %xmm1, %xmm1   # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0   # s += xmm1

    incq    %r12
    jmp     .Linner

.Linnerdone:
    vmovsd  %xmm0, (%rbp,%rax,8)  # y[i] = s
    incq    %rax
    jmp     .Lrowloop

.Ldone:
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size spmv, .-spmv
