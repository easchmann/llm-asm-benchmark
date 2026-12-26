# spmv: y = A * x for a CSR sparse matrix
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 argument layout:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,     [rsp+8] = y (7th arg, on stack)

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %r10           # r10 = y (7th argument)
    pushq   %rbx
    pushq   %rbp
    xorq    %r11, %r11              # i = 0
    testq   %rdi, %rdi
    jle     .Ldone

.Louter:
    movq    (%rdx,%r11,8), %rax     # k   = rowptr[i]
    movq    8(%rdx,%r11,8), %rsi    # end = rowptr[i+1]

    xorpd   %xmm0, %xmm0            # four partial sums
    xorpd   %xmm5, %xmm5
    xorpd   %xmm6, %xmm6
    xorpd   %xmm7, %xmm7

    # limit = k + ((end - k) & ~3): range handled by the 4x unrolled loop
    movq    %rsi, %rbx
    subq    %rax, %rbx
    andq    $-4, %rbx
    addq    %rax, %rbx              # rbx = limit

    cmpq    %rbx, %rax
    jge     .Ltail_start

    .p2align 4
.Lunroll4:
    movq    0(%rcx,%rax,8), %rbp    # col[k]
    movsd   0(%r8,%rax,8), %xmm1    # val[k]
    mulsd   0(%r9,%rbp,8), %xmm1    # * x[col[k]]
    addsd   %xmm1, %xmm0

    movq    8(%rcx,%rax,8), %rbp
    movsd   8(%r8,%rax,8), %xmm2
    mulsd   0(%r9,%rbp,8), %xmm2
    addsd   %xmm2, %xmm5

    movq    16(%rcx,%rax,8), %rbp
    movsd   16(%r8,%rax,8), %xmm3
    mulsd   0(%r9,%rbp,8), %xmm3
    addsd   %xmm3, %xmm6

    movq    24(%rcx,%rax,8), %rbp
    movsd   24(%r8,%rax,8), %xmm4
    mulsd   0(%r9,%rbp,8), %xmm4
    addsd   %xmm4, %xmm7

    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lunroll4

.Ltail_start:
    cmpq    %rsi, %rax              # any remaining nonzeros (0..3)?
    jge     .Lreduce

    .p2align 4
.Ltail:
    movq    (%rcx,%rax,8), %rbp
    movsd   (%r8,%rax,8), %xmm1
    mulsd   (%r9,%rbp,8), %xmm1
    addsd   %xmm1, %xmm0
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .Ltail

.Lreduce:
    addsd   %xmm5, %xmm0
    addsd   %xmm6, %xmm0
    addsd   %xmm7, %xmm0
    movsd   %xmm0, (%r10,%r11,8)    # y[i] = s

    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Louter

.Ldone:
    popq    %rbp
    popq    %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
