# spmv: CSR sparse matrix-vector multiply
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 calling convention:
#   rdi      = nrows
#   rsi      = ncols          (unused)
#   rdx      = rowptr
#   rcx      = col
#   r8       = val
#   r9       = x
#   8(%rsp)  = y              (stack argument)
#
# For each row i:
#   y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
#
# Register use:
#   rax = current nonzero index k
#   rdx = &rowptr[i]          (advanced one row at a time)
#   rdi = &rowptr[nrows]      (row loop end marker)
#   r10 = &y[i]
#   r11 = nonzeros remaining in current row
#   rsi, rbx, r12, r13 = column indices for the 4-wide block
#   ymm3 = 4-lane partial sums, xmm0 = scalar/horizontal sum

    .text
    .p2align 4
    .globl  spmv
    .type   spmv, @function
spmv:
    mov     8(%rsp), %r10               # r10 = y (read before pushes)
    push    %rbx
    push    %r12
    push    %r13
    lea     (%rdx,%rdi,8), %rdi         # rdi = &rowptr[nrows]
    mov     (%rdx), %rax                # rax = k = rowptr[0]

    .p2align 4
.Lrow_loop:
    vxorpd  %xmm0, %xmm0, %xmm0         # scalar partial sum = 0
    vxorpd  %ymm3, %ymm3, %ymm3         # 4-lane vector partial sums = 0
    mov     8(%rdx), %rsi               # row end = rowptr[i+1]
    sub     %rax, %rsi
    mov     %rsi, %r11                  # r11 = nnz in this row
    cmp     $4, %r11
    jl      .Lhoriz                     # short or empty row -> tail only

    .p2align 4
.Lvec4:                                 # process 4 nonzeros per iteration
    mov     (%rcx,%rax,8), %rsi         # col[k]
    mov     8(%rcx,%rax,8), %rbx        # col[k+1]
    mov     16(%rcx,%rax,8), %r12       # col[k+2]
    mov     24(%rcx,%rax,8), %r13       # col[k+3]
    vmovsd  (%r9,%rsi,8), %xmm1         # x[col[k]]   -> lane 0
    vmovhpd (%r9,%rbx,8), %xmm1, %xmm1  # x[col[k+1]] -> lane 1
    vmovsd  (%r9,%r12,8), %xmm2         # x[col[k+2]] -> lane 2
    vmovhpd (%r9,%r13,8), %xmm2, %xmm2  # x[col[k+3]] -> lane 3
    vinsertf128 $1, %xmm2, %ymm1, %ymm1 # ymm1 = x[col[k..k+3]]
    vmulpd  (%r8,%rax,8), %ymm1, %ymm1  # ymm1 = val[k..k+3] * x[col[k..k+3]]
    vaddpd  %ymm1, %ymm3, %ymm3         # accumulate
    add     $4, %rax
    sub     $4, %r11
    cmp     $4, %r11
    jge     .Lvec4

.Lhoriz:                                # horizontal sum of ymm3 into xmm0
    vextractf128 $1, %ymm3, %xmm1
    vaddpd  %xmm1, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    test    %r11, %r11                  # scalar tail: 0..3 remaining entries
    jle     .Lstore
    .p2align 4
.Ltail:
    mov     (%rcx,%rax,8), %rsi         # column index
    vmovsd  (%r9,%rsi,8), %xmm1         # x[col[k]]
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1  # * val[k]
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    dec     %r11
    jne     .Ltail

.Lstore:
    vmovsd  %xmm0, (%r10)               # y[i] = row sum
    add     $8, %r10
    add     $8, %rdx                    # advance rowptr to next row
    cmp     %rdi, %rdx
    jb      .Lrow_loop

    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
