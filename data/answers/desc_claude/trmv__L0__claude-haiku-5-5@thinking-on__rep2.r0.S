# trmv: y = tril(L) * x for an n x n row-major lower-triangular matrix.
#
# void trmv(long n, const double *L, const double *x, double *y)
#
# System V AMD64 arguments:
#   rdi = n, rsi = L, rdx = x, rcx = y
#
# Each row i computes y[i] = sum_{j=0..i} L[i*n + j] * x[j].
# The inner dot product uses SSE2 packed doubles, unrolled by 4 with two
# accumulators, followed by a 2-wide step and a scalar tail. Unaligned
# loads (movupd) are used throughout. Only caller-saved registers are used.
# No other functions are called.

        .text
        .globl  trmv
        .type   trmv, @function

trmv:
        testq   %rdi, %rdi              # if n <= 0, nothing to do
        jle     .Ldone

        leaq    (,%rdi,8), %r10         # r10 = row stride in bytes (n*8)
        movq    %rsi, %r9               # r9  = pointer to row i of L
        xorl    %r8d, %r8d              # r8  = i

.Lrow:
        cmpq    %rdi, %r8               # for i in [0, n)
        jge     .Ldone

        leaq    1(%r8), %rax            # rax = count = i + 1 (terms j = 0..i)
        xorpd   %xmm0, %xmm0            # accumulator A (2 lanes)
        xorpd   %xmm3, %xmm3            # accumulator B (2 lanes)
        xorl    %r11d, %r11d            # r11 = j

# ---- main loop: 4 products per iteration ----
.Lvec4:
        leaq    4(%r11), %rsi
        cmpq    %rax, %rsi              # need j+4 <= count
        ja      .Lvec2

        movupd  (%r9,%r11,8), %xmm1
        movupd  (%rdx,%r11,8), %xmm2
        mulpd   %xmm2, %xmm1
        addpd   %xmm1, %xmm0

        movupd  16(%r9,%r11,8), %xmm1
        movupd  16(%rdx,%r11,8), %xmm2
        mulpd   %xmm2, %xmm1
        addpd   %xmm1, %xmm3

        addq    $4, %r11
        jmp     .Lvec4

# ---- one 2-wide step ----
.Lvec2:
        leaq    2(%r11), %rsi
        cmpq    %rax, %rsi              # need j+2 <= count
        ja      .Ltail

        movupd  (%r9,%r11,8), %xmm1
        movupd  (%rdx,%r11,8), %xmm2
        mulpd   %xmm2, %xmm1
        addpd   %xmm1, %xmm0

        addq    $2, %r11

# ---- combine accumulators into lane 0 of xmm0 ----
.Ltail:
        addpd   %xmm3, %xmm0            # xmm0 = [a0+a2, a1+a3]
        movapd  %xmm0, %xmm1
        unpckhpd %xmm1, %xmm1           # xmm1 low = high lane of xmm0
        addsd   %xmm1, %xmm0            # xmm0 low = total

# ---- scalar remainder ----
.Lscalar:
        cmpq    %rax, %r11
        jae     .Lstore
        movsd   (%r9,%r11,8), %xmm1
        mulsd   (%rdx,%r11,8), %xmm1
        addsd   %xmm1, %xmm0
        incq    %r11
        jmp     .Lscalar

.Lstore:
        movsd   %xmm0, (%rcx,%r8,8)    # y[i] = sum
        addq    %r10, %r9               # advance row pointer to row i+1
        incq    %r8
        jmp     .Lrow

.Ldone:
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
