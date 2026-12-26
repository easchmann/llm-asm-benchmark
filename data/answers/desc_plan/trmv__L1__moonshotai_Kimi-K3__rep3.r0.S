/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * Lower-triangular matrix-vector multiply (row-major L):
 *     y[i] = sum_{j=0..i} L[i*n + j] * x[j]      for i = 0 .. n-1
 *
 * System V AMD64 calling convention:
 *     rdi = n (signed long, n >= 1)
 *     rsi = L (n x n, row-major; only lower triangle read)
 *     rdx = x (n doubles)
 *     rcx = y (n doubles, output only)
 *
 * Register use:
 *     rax = row stride of L in bytes (8*n), constant
 *     rsi = pointer to L[i][0], advanced by rax each row
 *     r8  = i (row index)
 *     r9  = j (column index, counts in elements)
 *     r10 = m  = i+1       (number of live terms in row i)
 *     r11 = m4 = m & -4    (vector-loop bound, multiple of 4)
 *     ymm0 = vector accumulator (4 double partial sums)
 *     xmm0 = scalar sum after horizontal reduction
 *     ymm1/xmm1 = scratch
 *
 * AVX (256-bit) 4-wide dot product per row, horizontal reduction,
 * scalar tail for m mod 4 elements. No calls, no stack use, no
 * callee-saved registers touched. Unaligned loads/stores only, so
 * nothing out of bounds is ever read (j <= i always holds).
 */
    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    leaq    (,%rdi,8), %rax       # rax = 8*n, row stride in bytes
    xorl    %r8d, %r8d            # i = 0

.Lrow_loop:
    leaq    1(%r8), %r10          # m = i + 1
    movq    %r10, %r11
    andq    $-4, %r11             # m4 = m rounded down to a multiple of 4
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator = 0
    xorl    %r9d, %r9d            # j = 0

    /* vector loop: j = 0 .. m4-1, 4 doubles per step */
.Lvec_loop:
    cmpq    %r11, %r9
    jge     .Lreduce
    vmovupd (%rsi,%r9,8), %ymm1   # L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1   # * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lvec_loop

    /* reduce ymm0 to a scalar in the low double of xmm0 */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1 # high 2 partial sums
    vaddpd  %xmm1, %xmm0, %xmm0   # 2 partial sums remain
    vunpckhpd %xmm0, %xmm0, %xmm1 # copy high double down
    vaddsd  %xmm1, %xmm0, %xmm0   # full sum in low double

    /* scalar tail: j = m4 .. m-1 (0..3 iterations) */
.Ltail_loop:
    cmpq    %r10, %r9
    jge     .Lrow_done
    vmovsd  (%rsi,%r9,8), %xmm1   # L[i][j]
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1   # * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r9
    jmp     .Ltail_loop

.Lrow_done:
    vmovsd  %xmm0, (%rcx,%r8,8)   # y[i] = sum
    addq    %rax, %rsi            # advance to next row of L
    addq    $1, %r8               # i++
    cmpq    %rdi, %r8
    jl      .Lrow_loop            # while i < n

    vzeroupper
    ret
    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
