# spmv.S - CSR sparse matrix-vector product, y = A*x
# GNU as, AT&T syntax, x86-64 System V ABI
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Register use on entry:
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,      y is the 7th argument at 8(%rsp)
#
# Inside the function:
#   rax = i (row index), r10 = y, r11 = k (nonzero index),
#   r12 = rowptr[i+1] (end of row), rbx = col[k] (temporary),
#   xmm0 = running sum s, xmm1 = product temporary.
#
# Summation order matches the C reference (s += val[k]*x[col[k]]),
# and no FMA is used, so results are bit-identical to the plain C loop.

    .text
    .globl  spmv
    .type   spmv, @function

spmv:
    mov     8(%rsp), %r10           # r10 = y (7th argument, read before pushes)
    push    %rbx
    push    %r12
    xor     %eax, %eax              # i = 0

.Lrow:
    cmp     %rdi, %rax              # if i >= nrows, done
    jge     .Ldone

    mov     (%rdx,%rax,8), %r11     # k   = rowptr[i]
    mov     8(%rdx,%rax,8), %r12    # end = rowptr[i+1]
    pxor    %xmm0, %xmm0            # s = 0.0

    cmp     %r12, %r11              # empty row?
    jge     .Lstore

.Lnz:
    mov     (%rcx,%r11,8), %rbx     # rbx = col[k]
    movsd   (%r9,%rbx,8), %xmm1     # xmm1 = x[col[k]]
    mulsd   (%r8,%r11,8), %xmm1     # xmm1 = val[k] * x[col[k]]
    addsd   %xmm1, %xmm0            # s += product
    inc     %r11
    cmp     %r12, %r11
    jl      .Lnz

.Lstore:
    movsd   %xmm0, (%r10,%rax,8)    # y[i] = s
    inc     %rax
    jmp     .Lrow

.Ldone:
    pop     %r12
    pop     %rbx
    ret

    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
