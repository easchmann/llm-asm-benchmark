# spmv: y = A * x, where A is nrows x ncols sparse matrix in CSR format.
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# SysV AMD64 calling convention:
#   rdi = nrows
#   rsi = ncols   (unused)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y   = 7th argument, passed on the stack at 8(%rsp) at entry.

    .text
    .globl spmv
    .type spmv, @function

spmv:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # After 5 pushes (40 bytes), the 7th stack argument (y) that was at
    # 8(%rsp) on entry is now at 8+40 = 48(%rsp).
    mov     48(%rsp), %r11      # r11 = y pointer

    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdx, %r12          # r12 = pointer into rowptr, current row
    mov     (%r12), %rax        # rax = rowptr[i]  (start index)

.Lrowloop:
    mov     8(%r12), %r13       # r13 = rowptr[i+1] (end index)
    xorpd   %xmm0, %xmm0        # sum = 0.0

    cmp     %rax, %r13
    jle     .Lrowend            # if end <= start, row is empty

.Lnzloop:
    mov     (%rcx,%rax,8), %r14      # r14 = col[j]
    movsd   (%r8,%rax,8), %xmm1      # xmm1 = val[j]
    movsd   (%r9,%r14,8), %xmm2      # xmm2 = x[col[j]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    cmp     %rax, %r13
    jne     .Lnzloop

.Lrowend:
    movsd   %xmm0, (%r11)
    add     $8, %r11
    add     $8, %r12
    mov     %r13, %rax          # next row's start = this row's end
    dec     %rdi
    jnz     .Lrowloop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size spmv, .-spmv
