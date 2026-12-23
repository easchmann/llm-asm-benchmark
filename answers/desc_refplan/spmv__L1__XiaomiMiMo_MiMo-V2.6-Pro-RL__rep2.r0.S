    .text
    .globl  spmv
    .type   spmv, @function
    .p2align 4

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# register map (System V):
#   rdi = nrows (count of remaining rows)
#   rsi = ncols (unused) -> reused as end = rowptr[i+1]
#   rdx = pointer to rowptr[i]      (advances by 8 per row)
#   rcx = col  (base)
#   r8  = val  (base)
#   r9  = x    (base)
#   r10 = y    (pointer to y[i], loaded from 8(%rsp); advances by 8 per row)
#   rax = k    (current nonzero position)
#   r11 = col[k]
#   xmm0 = row sum, xmm1 = scratch
spmv:
    # seventh argument sits at 8(%rsp) (return address is at (%rsp)).
    # nothing is pushed/popped in this function, so the stack stays unchanged.
    movq    8(%rsp), %r10              # r10 = y

.Lrow_loop:
    movq    (%rdx), %rax               # rax = k    = rowptr[i]
    movq    8(%rdx), %rsi              # rsi = end  = rowptr[i+1]  (always valid)
    vxorpd  %xmm0, %xmm0, %xmm0        # sum = 0.0
    cmpq    %rsi, %rax
    jge     .Lrow_done                 # empty row -> store 0.0

    .p2align 4
.Lnz_loop:
    movq    (%rcx,%rax,8), %r11        # r11 = col[k]
    vmovsd  (%r8,%rax,8), %xmm1        # xmm1 = val[k]
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1 # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0        # sum += ...
    incq    %rax                       # k++
    cmpq    %rsi, %rax
    jl      .Lnz_loop

.Lrow_done:
    vmovsd  %xmm0, (%r10)              # y[i] = sum
    addq    $8, %rdx                   # advance rowptr pointer
    addq    $8, %r10                   # advance y pointer
    decq    %rdi                       # remaining rows--
    jg      .Lrow_loop

    ret

    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
