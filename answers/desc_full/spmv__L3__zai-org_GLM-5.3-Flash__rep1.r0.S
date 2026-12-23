# spmv -- sparse matrix (CSR) times dense vector, y = A * x
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 register assignment on entry:
#   rdi = nrows
#   rsi = ncols                 (not needed by the algorithm itself)
#   rdx = rowptr   (nrows+1 entries)
#   rcx = col      (nnz entries)
#   r8  = val      (nnz entries)
#   r9  = x        (ncols entries)
#   8(%rsp) = y    (nrows entries, first stack argument)
#
# Uses only SSE2/AVX scalar-double instructions. No calls, no AVX-512.

    .text
    .globl spmv
    .p2align 4

spmv:
    # Load the 7th (stack) argument before modifying the stack.
    movq    8(%rsp), %r11          # r11 = y

    pushq   %rbx                    # callee-saved registers we clobber
    pushq   %r12

    movq    %rdx, %r10              # r10 = current rowptr cursor

    # Per-row registers:
    #   rdi : rows remaining
    #   r10 : pointer into rowptr
    #   r11 : pointer into y
    #   rcx : base of col array (preserved across rows)
    #   r8  : base of val array (preserved across rows)
    #   r9  : base of x array   (preserved across rows)

.Lrow_loop:
    movq    (%r10), %rax            # rax = rowptr[i]   (start index)
    movq    8(%r10), %rdx           # rdx = rowptr[i+1] (end index)
    addq    $8, %r10                # advance rowptr cursor
    subq    %rax, %rdx              # rdx = number of nonzeros in this row

    leaq    (%rcx,%rax,8), %rsi     # rsi = &col[start]
    leaq    (%r8, %rax,8), %r12     # r12 = &val[start]

    vpxor   %xmm0, %xmm0, %xmm0     # row accumulator = 0.0

    testq   %rdx, %rdx
    jz      .Lstore                 # empty row -> result is 0.0

.Lnz_loop:
    vmovsd  (%r12), %xmm1           # xmm1 = val[k]
    movq    (%rsi), %rax            # rax = col[k]
    vmulsd  (%r9,%rax,8), %xmm1, %xmm1   # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0     # acc += val[k] * x[col[k]]

    addq    $8, %rsi                # advance col pointer
    addq    $8, %r12                # advance val pointer
    subq    $1, %rdx
    jnz     .Lnz_loop

.Lstore:
    vmovsd  %xmm0, (%r11)           # y[i] = acc
    addq    $8, %r11                # advance y pointer
    subq    $1, %rdi
    jnz     .Lrow_loop

    popq    %r12
    popq    %rbx
    ret

    .size   spmv, . - spmv
