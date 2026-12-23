/* void trmv(long n, const double *L, const double *x, double *y)
 *
 * y = L x, with L n x n lower triangular, row-major.
 * Only elements with j <= i of row i are read; the strict upper
 * triangle is never accessed.
 *
 * Register use (System V):
 *   rdi = n (then reused as the row length i+1)
 *   rsi = L, rdx = x, rcx = y
 *   r8  = n
 *   r9  = i (row index)
 *   r10 = pointer to row i of L
 *   r11 = j (column index)
 *   xmm0, xmm1 = partial-sum accumulators (2 lanes each)
 */

    .text
    .globl trmv
    .type  trmv, @function

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r8               # r8 = n
    xorl    %r9d, %r9d              # i = 0

.Lrow:
    # r10 = L + i*n*8
    movq    %r9, %rax
    imulq   %r8, %rax
    leaq    (%rsi,%rax,8), %r10

    leaq    1(%r9), %rdi            # limit = i + 1 (number of terms in row i)
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorl    %r11d, %r11d            # j = 0

    # Main loop: 4 terms per iteration
.Lj4:
    leaq    4(%r11), %rax
    cmpq    %rdi, %rax
    jg      .Lj2
    movupd  (%r10,%r11,8), %xmm2
    movupd  (%rdx,%r11,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    movupd  16(%r10,%r11,8), %xmm4
    movupd  16(%rdx,%r11,8), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm1
    addq    $4, %r11
    jmp     .Lj4

    # Up to one 2-term block
.Lj2:
    leaq    2(%r11), %rax
    cmpq    %rdi, %rax
    jg      .Lj1
    movupd  (%r10,%r11,8), %xmm2
    movupd  (%rdx,%r11,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    addq    $2, %r11

    # At most one remaining term
.Lj1:
    cmpq    %rdi, %r11
    jge     .Lreduce
    movsd   (%r10,%r11,8), %xmm2
    mulsd   (%rdx,%r11,8), %xmm2
    addsd   %xmm2, %xmm0

.Lreduce:
    addpd   %xmm1, %xmm0            # merge accumulators
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1           # bring high lane down
    addsd   %xmm1, %xmm0            # horizontal sum in low lane
    movsd   %xmm0, (%rcx,%r9,8)     # y[i] = sum

    incq    %r9
    cmpq    %r8, %r9
    jl      .Lrow

.Ldone:
    ret

    .size  trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
