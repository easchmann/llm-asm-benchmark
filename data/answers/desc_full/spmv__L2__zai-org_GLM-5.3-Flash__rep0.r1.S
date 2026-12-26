# spmv - sparse matrix (CSR) times dense vector: y = M x
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 ABI:
#   rdi = nrows
#   rsi = ncols            (unused; kept for signature completeness)
#   rdx = rowptr  (nrows+1 entries)
#   rcx = col     (column indices, long)
#   r8  = val     (nonzero values)
#   r9  = x       (dense input vector)
#   y   = 7th argument, on the stack

    .text
    .globl spmv
    .p2align 4

spmv:
    # callee-saved registers used in the loop body
    push %rbx
    push %r12
    push %r13

    # 7th argument (y) lives at 8(%rsp) before any push -> 8 + 24 = 32(%rsp) after 3 pushes
    mov 32(%rsp), %r10          # r10 = y

    xor %ebx, %ebx              # i = 0
    jmp .Lrow_check

.Lrow_loop:
    # start = rowptr[i], end = rowptr[i+1]
    mov (%rdx,%rbx,8), %r11     # r11 = rowptr[i]      (j = start index)
    lea 1(%rbx), %rax
    mov (%rdx,%rax,8), %r12     # r12 = rowptr[i+1]    (end index)

    vxorpd %xmm0, %xmm0, %xmm0  # acc = 0.0 (handles empty rows)

.Lcol_loop:
    cmp %r12, %r11              # j < rowptr[i+1] ?
    jge .Lrow_store
    mov (%rcx,%r11,8), %r13     # r13 = col[j]
    vmovsd (%r8,%r11,8), %xmm1  # xmm1 = val[j]
    vmulsd (%r9,%r13,8), %xmm1, %xmm1   # xmm1 = val[j] * x[col[j]]
    vaddsd %xmm1, %xmm0, %xmm0  # acc += ...
    inc %r11
    jmp .Lcol_loop

.Lrow_store:
    vmovsd %xmm0, (%r10)        # y[i] = sum
    add $8, %r10
    inc %rbx

.Lrow_check:
    cmp %rdi, %rbx              # i < nrows ?
    jl .Lrow_loop

    pop %r13
    pop %r12
    pop %rbx
    ret
