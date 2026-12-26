    .text
    .globl  spmv
    .type   spmv, @function
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,     [rsp+8] = y   (7th arg passed on stack)
spmv:
    mov     8(%rsp), %r10           # r10 = y

.Lrow_loop:
    mov     (%rdx), %rax            # rax = j   = rowptr[i]
    mov     8(%rdx), %rsi           # rsi = end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0.0

.Lcol_loop:                         # for (j = rowptr[i]; j < rowptr[i+1]; j++)
    cmp     %rsi, %rax
    jae     .Lrow_done              # handles empty rows (sum stays 0.0)
    mov     (%rcx,%rax,8), %r11     # r11 = col[j]
    vmovsd  (%r8,%rax,8), %xmm1     # xmm1 = val[j]
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1   # xmm1 = val[j] * x[col[j]]
    vaddsd  %xmm1, %xmm0, %xmm0     # sum += val[j] * x[col[j]]
    inc     %rax
    jmp     .Lcol_loop

.Lrow_done:
    vmovsd  %xmm0, (%r10)           # y[i] = sum
    add     $8, %rdx                # advance rowptr
    add     $8, %r10                # advance y
    dec     %rdi
    jnz     .Lrow_loop              # nrows >= 1, so do/while is safe

    ret
    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
