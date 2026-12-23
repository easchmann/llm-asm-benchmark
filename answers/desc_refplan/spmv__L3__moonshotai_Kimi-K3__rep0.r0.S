    .text
    .globl  spmv
    .type   spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,     8(%rsp) = y
#
# Register use (all caller-saved, nothing pushed):
#   rdi  = remaining row count
#   rdx  = &rowptr[i]          (advances by 8 per row)
#   r10  = &y[i]               (advances by 8 per row)
#   rax  = k    (current nonzero position)
#   rsi  = end  (rowptr[i+1]; ncols is not otherwise needed)
#   r11  = col[k]
#   xmm0 = row sum, xmm1 = temporary

spmv:
    movq    8(%rsp), %r10           # load y (7th argument)

.Lrow_loop:
    testq   %rdi, %rdi
    jz      .Ldone                  # no rows left -> return

    movq    (%rdx), %rax            # k   = rowptr[i]
    movq    8(%rdx), %rsi           # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0.0

.Linner_loop:
    cmpq    %rsi, %rax              # while (k < end)
    jge     .Lrow_end

    movq    (%rcx,%rax,8), %r11     # r11 = col[k]
    vmovsd  (%r8,%rax,8), %xmm1     # xmm1 = val[k]
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1  # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0     # sum += ...
    incq    %rax                    # k++
    jmp     .Linner_loop

.Lrow_end:
    vmovsd  %xmm0, (%r10)           # y[i] = sum  (also for empty rows)
    addq    $8, %rdx                # next rowptr
    addq    $8, %r10                # next y element
    decq    %rdi                    # one less row
    jmp     .Lrow_loop

.Ldone:
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
