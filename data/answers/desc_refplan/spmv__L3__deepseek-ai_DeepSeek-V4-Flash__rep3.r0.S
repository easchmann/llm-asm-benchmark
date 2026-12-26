    .text
    .globl spmv

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# System V: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, y at 8(%rsp)
spmv:
    movq    8(%rsp), %r10      # r10 = y
    xorl    %eax, %eax         # k = 0 (used for row processing)

.Lrow_loop:
    testq   %rdi, %rdi
    jle     .Ldone             # if nrows <= 0, exit

    # Load row boundaries
    movq    (%rdx), %rax       # k = rowptr[i]
    movq    8(%rdx), %rsi      # end = rowptr[i+1]

    # Initialize row sum to 0.0
    xorpd   %xmm0, %xmm0

.Linner_loop:
    cmpq    %rsi, %rax
    jge     .Lrow_done         # if k >= end, row finished

    # Load col[k] and val[k]
    movq    (%rcx,%rax,8), %r11   # r11 = col[k]
    movsd   (%r8,%rax,8), %xmm1   # xmm1 = val[k]

    # Multiply by x[col[k]]
    mulsd   (%r9,%r11,8), %xmm1   # xmm1 *= x[r11]

    # Add to sum
    addsd   %xmm1, %xmm0

    incq    %rax               # k++
    jmp     .Linner_loop

.Lrow_done:
    # Store sum to y[i]
    movsd   %xmm0, (%r10)

    # Advance: rowptr += 8, y += 8, nrows--
    addq    $8, %rdx
    addq    $8, %r10
    decq    %rdi
    jmp     .Lrow_loop

.Ldone:
    ret
