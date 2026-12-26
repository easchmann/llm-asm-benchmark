    .text
    .p2align 4,,15
    .globl nrm2
    .type nrm2, @function
nrm2:
    /* nrm2(long n, const double *x)
     *   SysV AMD64:  rdi = n, rsi = x, result in xmm0
     *
     * Computes s = 0.0; for i in [0,n): s += x[i]*x[i]; return sqrt(s).
     * The accumulation is performed strictly in increasing index order, with a
     * separate multiply and add (no FMA), so the floating-point result bits are
     * identical to that of the reference C loop.
     */

    xorpd   %xmm0, %xmm0            /* s = 0.0 (= sqrt(0.0) for the n <= 0 case) */
    testq   %rdi, %rdi
    jle     .Lret                   /* n <= 0: return 0.0 (not expected) */

    movq    %rdi, %rdx
    andq    $3, %rdx                /* rdx = n % 4  -> tail count */
    movq    %rdi, %rcx
    subq    %rdx, %rcx              /* rcx = n - tail (multiple of 4) */
    jle     .Ltail                  /* fewer than 4 elements */

    .p2align 4
.Lloop4:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    movsd   8(%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    movsd   16(%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    movsd   24(%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    addq    $32, %rsi
    subq    $4, %rcx
    jg      .Lloop4

.Ltail:
    testq   %rdx, %rdx
    jz      .Lsqrt

.Lloop1:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    decq    %rdx
    jnz     .Lloop1

.Lsqrt:
    sqrtsd  %xmm0, %xmm0            /* IEEE-754 correctly rounded sqrt */
.Lret:
    ret

    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
