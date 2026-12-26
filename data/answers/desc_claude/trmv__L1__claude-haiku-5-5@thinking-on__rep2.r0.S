/* void trmv(long n, const double *L, const double *x, double *y)
 *
 * Computes y[i] = sum_{j=0..i} L[i*n + j] * x[j] for i = 0..n-1.
 * Only the lower triangle (j <= i) of L is read.
 *
 * Register use (System V AMD64):
 *   rdi = n, rsi = row pointer (&L[i*n]), rdx = x, rcx = y
 *   r8  = i, r10 = count = i+1, r11 = count & -4, rax = j
 *   r9  = scratch
 *   xmm0, xmm3 = partial-sum accumulators, xmm1/2/4/5 = temporaries
 * Only caller-saved registers are used, so nothing needs to be saved.
 */

    .text
    .globl trmv
    .type  trmv, @function

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %r8d, %r8d                  # i = 0
                                        # rsi already points at row 0

.Lrow:
    leaq    1(%r8), %r10                # count = i + 1
    movq    %r10, %r11
    andq    $-4, %r11                   # r11 = count rounded down to multiple of 4
    xorpd   %xmm0, %xmm0
    xorpd   %xmm3, %xmm3
    xorl    %eax, %eax                  # j = 0

    # ---- main loop: 4 elements per iteration, two accumulators ----
.Lquad:
    cmpq    %r11, %rax
    jae     .Lpair
    movupd  (%rsi,%rax,8), %xmm1
    movupd  (%rdx,%rax,8), %xmm2
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    movupd  16(%rsi,%rax,8), %xmm4
    movupd  16(%rdx,%rax,8), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm3
    addq    $4, %rax
    jmp     .Lquad

    # ---- at most one pair of elements remains ----
.Lpair:
    leaq    2(%rax), %r9
    cmpq    %r10, %r9
    ja      .Lcombine                   # fewer than 2 remain
    movupd  (%rsi,%rax,8), %xmm1
    movupd  (%rdx,%rax,8), %xmm2
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    addq    $2, %rax

    # ---- combine the two vector accumulators, then horizontal add ----
.Lcombine:
    addpd   %xmm3, %xmm0
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd   %xmm1, %xmm0                # low lane = sum of all lanes

    # ---- at most one scalar element remains ----
    cmpq    %r10, %rax
    jae     .Lstore
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0

.Lstore:
    movsd   %xmm0, (%rcx,%r8,8)         # y[i] = sum

    leaq    (%rsi,%rdi,8), %rsi         # advance row pointer by n doubles
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow

.Ldone:
    ret

    .size  trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
