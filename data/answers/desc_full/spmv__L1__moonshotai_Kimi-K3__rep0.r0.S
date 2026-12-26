# spmv: CSR sparse matrix-vector multiply
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64:
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8 = val, r9 = x, 8(%rsp) = y
#
# For each row i: y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k]*x[col[k]]

    .text
    .p2align 4
    .globl  spmv
    .type   spmv, @function
spmv:
    mov     8(%rsp), %r10               # r10 = y (advanced one row at a time)
    lea     (%rdx,%rdi,8), %rdi         # rdi = &rowptr[nrows] (loop end marker)
    mov     (%rdx), %rax                # rax = k = rowptr[0]

    .p2align 4
.Lrow_loop:
    vxorpd  %xmm0, %xmm0, %xmm0         # scalar partial sum
    vxorpd  %ymm3, %ymm3, %ymm3         # 4-lane vector partial sums
    mov     8(%rdx), %rsi               # row end = rowptr[i+1]
    mov     %rsi, %r11
    sub     %rax, %r11                  # r11 = nonzeros remaining in this row
    cmp     $4, %r11
    jl      .Lhoriz                     # short row -> tail only

    .p2align 4
.Lvec4:
    vmovdqu (%rcx,%rax,8), %ymm1        # col[k..k+3] (64-bit indices)
    vpcmpeqd %ymm5, %ymm5, %ymm5        # gather mask = all ones
    vgatherqpd (%r9,%ymm1,8), %ymm5, %ymm2   # ymm2 = x[col[k..k+3]]
    vmulpd  (%r8,%rax,8), %ymm2, %ymm2  # ymm2 = val[k..k+3] * x[col[k..k+3]]
    vaddpd  %ymm2, %ymm3, %ymm3         # accumulate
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
    add     $8, %rdx                    # advance rowptr
    cmp     %rdi, %rdx
    jb      .Lrow_loop

    vzeroupper
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
