# spmv: Sparse matrix-vector multiply (CSR format)
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#            const double *val, const double *x, double *y)
#
# Argument registers (SysV AMD64):
#   rdi = nrows
#   rsi = ncols      (unused)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y   = 7th arg, passed on the stack at 8(%rsp) at entry

    .text
    .globl spmv
    .type spmv, @function

spmv:
    mov     8(%rsp), %r10        # r10 = y  (must read before pushing anything)

    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    xor     %r12, %r12           # r12 = i = 0

.Lrow_loop:
    cmp     %rdi, %r12
    jge     .Ldone

    mov     (%rdx,%r12,8), %r13      # r13 = k   = rowptr[i]
    mov     8(%rdx,%r12,8), %r14     # r14 = end = rowptr[i+1]

    xorpd   %xmm0, %xmm0             # xmm0 = accumulator = 0.0

.Lnz_loop:
    cmp     %r14, %r13
    jge     .Lstore

    mov     (%rcx,%r13,8), %rbx      # rbx = col[k]
    movsd   (%r8,%r13,8), %xmm1      # xmm1 = val[k]
    mulsd   (%r9,%rbx,8), %xmm1      # xmm1 = val[k] * x[col[k]]
    addsd   %xmm1, %xmm0             # accumulate

    inc     %r13
    jmp     .Lnz_loop

.Lstore:
    movsd   %xmm0, (%r10,%r12,8)     # y[i] = accumulator
    inc     %r12
    jmp     .Lrow_loop

.Ldone:
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size spmv, .-spmv
