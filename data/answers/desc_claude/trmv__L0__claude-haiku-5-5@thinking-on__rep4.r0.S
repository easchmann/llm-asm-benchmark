/* void trmv(long n, const double *L, const double *x, double *y)
 *
 * Computes y = tril(L) * x for an n x n row-major matrix L.
 * Only the lower triangle (j <= i) of L is read.
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Register use (all caller-saved, so nothing is pushed/popped):
 *   r8  = i (row index)
 *   r9  = pointer to row i of L (L + i*n)
 *   r10 = j (column index)
 *   r11 = i + 1 (number of terms in row i)
 *   rax = scratch loop limit
 *   xmm0, xmm1 = accumulators; xmm2..xmm5 = temporaries
 */

    .text
    .globl trmv
    .type  trmv, @function

trmv:
    xorl    %r8d, %r8d                  # i = 0

.Lrow:
    cmpq    %rdi, %r8                   # if i >= n, done
    jge     .Ldone

    movq    %r8, %r9
    imulq   %rdi, %r9                   # r9 = i * n
    leaq    (%rsi,%r9,8), %r9           # r9 = L + i*n (row pointer)

    leaq    1(%r8), %r11                # count = i + 1 terms (j = 0..i)

    xorpd   %xmm0, %xmm0                # acc0 = 0
    xorpd   %xmm1, %xmm1                # acc1 = 0
    xorl    %r10d, %r10d                # j = 0

    # Main loop: 4 elements per iteration, two packed accumulators.
    movq    %r11, %rax
    andq    $-4, %rax                   # rax = count rounded down to multiple of 4
.Lquad:
    cmpq    %rax, %r10
    jge     .Lpair
    movupd  (%r9,%r10,8), %xmm2         # L[i][j], L[i][j+1]
    movupd  (%rdx,%r10,8), %xmm3        # x[j],    x[j+1]
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    movupd  16(%r9,%r10,8), %xmm4       # L[i][j+2], L[i][j+3]
    movupd  16(%rdx,%r10,8), %xmm5      # x[j+2],    x[j+3]
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm1
    addq    $4, %r10
    jmp     .Lquad

    # At most one 2-element step remains.
.Lpair:
    leaq    2(%r10), %rax
    cmpq    %r11, %rax
    jg      .Lscalar                    # j+2 > count: no pair left
    movupd  (%r9,%r10,8), %xmm2
    movupd  (%rdx,%r10,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    addq    $2, %r10

    # At most one single element remains.
.Lscalar:
    cmpq    %r11, %r10
    jge     .Lreduce
    movsd   (%r9,%r10,8), %xmm2
    mulsd   (%rdx,%r10,8), %xmm2
    addsd   %xmm2, %xmm0

    # Combine accumulators and sum the two lanes.
.Lreduce:
    addpd   %xmm1, %xmm0                # xmm0 = (a0+b0, a1+b1)
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1               # xmm1 lane0 = lane1 of xmm0
    addsd   %xmm1, %xmm0                # xmm0 lane0 = full dot product

    movsd   %xmm0, (%rcx,%r8,8)         # y[i] = result

    incq    %r8
    jmp     .Lrow

.Ldone:
    ret

    .size  trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
