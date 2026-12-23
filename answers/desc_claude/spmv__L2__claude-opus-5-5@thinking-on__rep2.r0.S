# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# System V AMD64:
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,              8(%rsp) = y
#
# Registers inside the loop:
#   rdi = rows still to do (counts down to zero)
#   rdx = pointer to rowptr[i]
#   r10 = pointer to y[i]
#   rax = current nonzero index k
#   rsi = end index for the row (rowptr[i+1])
#   r11 = column index col[k]

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r10           # r10 = y
        movq    (%rdx), %rax            # k = rowptr[0]
        .p2align 4
.Lrow:
        movq    8(%rdx), %rsi           # end = rowptr[i+1]
        vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0.0
        cmpq    %rsi, %rax
        jge     .Lstore                 # empty row

        # Peel one iteration if the count is odd, then do pairs
        movq    %rsi, %r11
        subq    %rax, %r11
        testq   $1, %r11
        jz      .Lpair_check
        movq    (%rcx,%rax,8), %r11     # j = col[k]
        vmovsd  (%r8,%rax,8), %xmm1     # val[k]
        vmulsd  (%r9,%r11,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
.Lpair_check:
        cmpq    %rsi, %rax
        jge     .Lstore
        .p2align 4
.Lpair:
        movq    (%rcx,%rax,8), %r11
        vmovsd  (%r8,%rax,8), %xmm1
        vmulsd  (%r9,%r11,8), %xmm1, %xmm1
        movq    8(%rcx,%rax,8), %r11
        vmovsd  8(%r8,%rax,8), %xmm2
        vmulsd  (%r9,%r11,8), %xmm2, %xmm2
        vaddsd  %xmm1, %xmm0, %xmm0     # sequential order kept
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $2, %rax
        cmpq    %rsi, %rax
        jl      .Lpair

.Lstore:
        vmovsd  %xmm0, (%r10)           # y[i] = sum
        addq    $8, %r10
        addq    $8, %rdx
        movq    %rsi, %rax              # k = rowptr[i+1]
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
