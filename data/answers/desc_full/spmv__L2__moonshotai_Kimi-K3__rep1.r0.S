    .text
    .globl  spmv
    .type   spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 argument registers:
#   rdi = nrows
#   rsi = ncols        (not needed by the algorithm)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y is the 7th argument, passed on the stack at 8(%rsp) on entry.
#
# For each row i:
#     sum = 0.0
#     for j = rowptr[i] .. rowptr[i+1]-1:
#         sum += val[j] * x[col[j]]
#     y[i] = sum

spmv:
    pushq   %rbx                      # rbx is callee-saved; keep it intact
    movq    16(%rsp), %r10            # r10 = y (stack shift by the push above)
    testq   %rdi, %rdi
    jle     .Ldone                    # nothing to do if nrows <= 0
    xorl    %r11d, %r11d              # i = 0

.Lrow_loop:
    movq    (%rdx,%r11,8), %rax       # j   = rowptr[i]
    movq    8(%rdx,%r11,8), %rsi      # end = rowptr[i+1]
    xorpd   %xmm0, %xmm0              # sum = 0.0
    cmpq    %rsi, %rax
    jge     .Lstore                   # empty row: y[i] = 0.0

.Linner_loop:
    movq    (%rcx,%rax,8), %rbx       # k = col[j]
    movsd   (%r8,%rax,8), %xmm1       # xmm1 = val[j]
    mulsd   (%r9,%rbx,8), %xmm1       # xmm1 = val[j] * x[k]
    addsd   %xmm1, %xmm0              # sum += val[j] * x[k]
    incq    %rax                      # j++
    cmpq    %rsi, %rax
    jl      .Linner_loop              # repeat while j < end

.Lstore:
    movsd   %xmm0, (%r10,%r11,8)      # y[i] = sum
    incq    %r11                      # i++
    cmpq    %rdi, %r11
    jl      .Lrow_loop                # repeat while i < nrows

.Ldone:
    popq    %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
