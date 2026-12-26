# trmv: y = L * x, where L is an n x n row-major lower-triangular matrix.
# void trmv(long n, const double *L, const double *x, double *y)
#
# Register use:
#   rdi = n, rsi = L, rdx = x, rcx = y
#   r8  = i (row index)
#   r9  = j (column index within the row)
#   r10 = pointer to row i of L
#   r11 = i+1 (number of lower-triangular entries in row i)
#   xmm0, xmm1 = packed accumulators (SSE2)
#
# Only caller-saved registers are used, so no stack frame is needed.
# No FMA is used, so only SSE2 instructions appear.

        .text
        .globl  trmv
        .type   trmv, @function

trmv:
        testq   %rdi, %rdi
        jle     .Ldone

        xorq    %r8, %r8                # i = 0

.Lrow:
        movq    %r8, %rax
        imulq   %rdi, %rax              # rax = i * n
        leaq    (%rsi,%rax,8), %r10     # r10 = &L[i*n]
        leaq    1(%r8), %r11            # r11 = i + 1 (count of j <= i)

        xorpd   %xmm0, %xmm0
        xorpd   %xmm1, %xmm1
        xorq    %r9, %r9                # j = 0

        # Main loop: 4 doubles per iteration, two accumulators.
        leaq    -4(%r11), %rax          # while (j <= count - 4)
.Lj4:
        cmpq    %rax, %r9
        jg      .Lj2
        movupd  (%r10,%r9,8), %xmm2
        movupd  (%rdx,%r9,8), %xmm3
        mulpd   %xmm3, %xmm2
        addpd   %xmm2, %xmm0
        movupd  16(%r10,%r9,8), %xmm4
        movupd  16(%rdx,%r9,8), %xmm5
        mulpd   %xmm5, %xmm4
        addpd   %xmm4, %xmm1
        addq    $4, %r9
        jmp     .Lj4

        # One optional 2-wide step.
.Lj2:
        leaq    -2(%r11), %rax          # if (j <= count - 2)
        cmpq    %rax, %r9
        jg      .Ltail
        movupd  (%r10,%r9,8), %xmm2
        movupd  (%rdx,%r9,8), %xmm3
        mulpd   %xmm3, %xmm2
        addpd   %xmm2, %xmm0
        addq    $2, %r9

        # Scalar remainder (at most one element).
.Ltail:
        cmpq    %r11, %r9
        jge     .Lreduce
        movsd   (%r10,%r9,8), %xmm2
        movsd   (%rdx,%r9,8), %xmm3
        mulsd   %xmm3, %xmm2
        addsd   %xmm2, %xmm0
        incq    %r9
        jmp     .Ltail

        # Combine accumulators and reduce the two lanes to a scalar.
.Lreduce:
        addpd   %xmm1, %xmm0           # xmm0 = (a0+b0, a1+b1)
        movapd  %xmm0, %xmm1
        unpckhpd %xmm1, %xmm1          # xmm1 low = high lane of xmm0
        addsd   %xmm1, %xmm0           # xmm0 low = total dot product

        movsd   %xmm0, (%rcx,%r8,8)    # y[i] = result
        incq    %r8
        cmpq    %rdi, %r8
        jl      .Lrow

.Ldone:
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
