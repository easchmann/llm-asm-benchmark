# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
# r8 = val, r9 = x, 8(%rsp) = y

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r10           # r10 = y pointer
        testq   %rdi, %rdi
        jle     .Ldone
        movq    (%rdx), %r11            # r11 = k = rowptr[0]

.Lrow:
        movq    8(%rdx), %rsi           # rsi = end = rowptr[i+1]
        vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0.0
        cmpq    %rsi, %r11
        jge     .Lstore

.Linner:
        movq    (%rcx,%r11,8), %rax     # j = col[k]
        vmovsd  (%r8,%r11,8), %xmm1     # val[k]
        vmulsd  (%r9,%rax,8), %xmm1, %xmm1   # val[k] * x[j]
        vaddsd  %xmm1, %xmm0, %xmm0     # sum += ...
        incq    %r11
        cmpq    %rsi, %r11
        jl      .Linner

.Lstore:
        vmovsd  %xmm0, (%r10)           # y[i] = sum
        addq    $8, %r10
        addq    $8, %rdx
        movq    %rsi, %r11              # k = rowptr[i+1]
        decq    %rdi
        jnz     .Lrow

.Ldone:
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
