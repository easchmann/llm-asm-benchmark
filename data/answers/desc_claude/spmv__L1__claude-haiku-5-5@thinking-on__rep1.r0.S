# spmv: y = A * x for a CSR matrix (x86-64, System V ABI, GNU as, AT&T syntax)
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Arguments on entry:
#   rdi = nrows
#   rsi = ncols      (unused; no bounds checking is required)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) = y      (7th argument, on the stack)
#
# Registers:
#   r10 = i (row index)
#   rax = k (nonzero index)
#   rbx = end of row (rowptr[i+1])
#   r12 = column index col[k]
#   r15 = y
#   xmm0 = running row sum
#   xmm1 = temporary product
#
# Summation is performed left to right in one accumulator, which gives the
# same rounding as the straightforward C loop.

    .text
    .globl spmv
    .type  spmv, @function

spmv:
    push    %rbx
    push    %r12
    push    %r15

    # After three pushes, the 7th argument y is at 8 + 24 = 32(%rsp).
    mov     32(%rsp), %r15          # r15 = y

    xor     %r10, %r10              # i = 0

.Lrow_loop:
    cmp     %rdi, %r10              # if i >= nrows, done
    jge     .Ldone

    mov     (%rdx,%r10,8), %rax     # k   = rowptr[i]
    mov     8(%rdx,%r10,8), %rbx    # end = rowptr[i+1]
    pxor    %xmm0, %xmm0            # sum = 0.0

.Lnz_loop:
    cmp     %rbx, %rax              # if k >= end, row finished
    jge     .Lrow_store

    mov     (%rcx,%rax,8), %r12     # j = col[k]
    movsd   (%r8,%rax,8), %xmm1     # xmm1 = val[k]
    mulsd   (%r9,%r12,8), %xmm1     # xmm1 = val[k] * x[j]
    addsd   %xmm1, %xmm0            # sum += xmm1
    inc     %rax                    # k++
    jmp     .Lnz_loop

.Lrow_store:
    movsd   %xmm0, (%r15,%r10,8)    # y[i] = sum
    inc     %r10                    # i++
    jmp     .Lrow_loop

.Ldone:
    pop     %r15
    pop     %r12
    pop     %rbx
    ret

    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
