# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V ABI:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8 = val, r9 = x, 8(%rsp) = y
#
# Each row's sum is built in order k = rowptr[i] .. rowptr[i+1]-1,
# which matches the reference C loop bit for bit.

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbx
        pushq   %r12
        movq    24(%rsp), %r10          # y (offset +16 for the two pushes)

        xorl    %eax, %eax              # i = 0
        movq    (%rdx), %r11            # k = rowptr[0]

.Lrow:
        movq    8(%rdx,%rax,8), %rsi    # end = rowptr[i+1]
        xorpd   %xmm0, %xmm0            # sum = 0.0

        # unrolled by 2, still adding in order
        leaq    -1(%rsi), %r12          # end-1
.Lpair:
        cmpq    %r12, %r11
        jge     .Ltail
        movq    (%rcx,%r11,8), %rbx
        movsd   (%r8,%r11,8), %xmm1
        mulsd   (%r9,%rbx,8), %xmm1
        movq    8(%rcx,%r11,8), %rbx
        movsd   8(%r8,%r11,8), %xmm2
        mulsd   (%r9,%rbx,8), %xmm2
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        addq    $2, %r11
        jmp     .Lpair

.Ltail:
        cmpq    %rsi, %r11
        jge     .Lstore
        movq    (%rcx,%r11,8), %rbx
        movsd   (%r8,%r11,8), %xmm1
        mulsd   (%r9,%rbx,8), %xmm1
        addsd   %xmm1, %xmm0
        incq    %r11

.Lstore:
        movsd   %xmm0, (%r10,%rax,8)    # y[i] = sum
        movq    %rsi, %r11              # k = rowptr[i+1]
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lrow

        popq    %r12
        popq    %rbx
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
