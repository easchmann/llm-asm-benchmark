    .file   "spmv.S"
    .text
    .globl  spmv
    .type   spmv, @function
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 argument registers:
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,  y = 7th argument, passed on the stack
# Registers used:
#   r10 = i (row index), r11 = y, rax = k, rsi = row end, rbx = col[k]
#   xmm0 = running sum, xmm1 = product
spmv:
    pushq   %rbx                      # save callee-saved temp
    movq    16(%rsp), %r11            # y (7th arg: ret addr + saved rbx shift it to 16(%rsp))
    testq   %rdi, %rdi
    jle     .Lreturn                  # nothing to do if nrows <= 0
    xorq    %r10, %r10                # i = 0
.Lrow_loop:
    movq    (%rdx,%r10,8), %rax       # k   = rowptr[i]
    movq    8(%rdx,%r10,8), %rsi      # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0       # sum = 0.0
    cmpq    %rsi, %rax
    jge     .Lstore                   # empty row: store 0.0
.Linner_loop:
    movq    (%rcx,%rax,8), %rbx       # j = col[k]
    vmovsd  (%r9,%rbx,8), %xmm1       # x[j]
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0       # sum += val[k] * x[col[k]]
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .Linner_loop
.Lstore:
    vmovsd  %xmm0, (%r11,%r10,8)      # y[i] = sum
    addq    $1, %r10
    cmpq    %rdi, %r10
    jl      .Lrow_loop
.Lreturn:
    popq    %rbx
    ret
    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
