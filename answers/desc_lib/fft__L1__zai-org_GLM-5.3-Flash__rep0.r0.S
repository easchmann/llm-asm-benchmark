/*
    void fft(long n, const double *tw, const double *x, double *y)

    System V AMD64, GNU assembler, AT&T syntax.

    Computes y[k] = sum_j x[j] * w(j*k mod n), where
    w(m) = tw[m]           for 0 <= m < n/2
    w(m) = -tw[m - n/2]    for n/2 <= m < n

    Straightforward O(n^2) evaluation. The twiddle index m = (j*k) mod n
    is maintained incrementally in the inner loop. Since n is a power of
    two, m mod (n/2) = m & (n/2 - 1) and the negation flag is bit
    m & (n/2).  The sign is applied without branches by building a
    64-bit sign mask (0 or 0x8000000000000000) and xor'ing it into the
    loaded twiddle components.
*/
    .text
    .align 16
    .globl fft
    .type  fft, @function
fft:
    /* ---- special case n == 1: y[0] = x[0] (w(0) = 1) ---- */
    cmpq $1, %rdi
    jne .Lgeneral
    movsd (%rdx), %xmm0
    movsd %xmm0, (%rcx)
    movsd 8(%rdx), %xmm0
    movsd %xmm0, 8(%rcx)
    ret

.Lgeneral:
    push %rbx
    push %rbp
    push %r12

    /* rdi = n            (constant)                */
    /* rsi = tw           (constant base)           */
    /* rdx = x pointer    (advances, reset per k)   */
    /* rcx = y pointer    (advances per k)          */
    /* r8  = half = n/2                             */
    /* r9  = mask = half - 1                        */
    /* r10 = m = (j*k) mod n                        */
    /* r11 = k                                      */
    /* rbp = inner loop counter (j)                 */
    /* rbx = twiddle address scratch                */
    /* rax = sign-mask scratch                      */
    /* r12 = x base                                 */

    mov %rdx, %r12                 /* save x base */
    mov %rdi, %r8
    shr $1, %r8                    /* half = n/2 */
    lea -1(%r8), %r9               /* mask = half - 1 */

    xorpd %xmm6, %xmm6             /* acc_re = 0 */
    xorpd %xmm7, %xmm7             /* acc_im = 0 */
    xor %r11d, %r11d               /* k = 0 */

.Lkloop:
    mov %r12, %rdx                 /* x pointer back to x[0] */
    xor %r10d, %r10d               /* m = 0 */
    mov %rdi, %rbp                 /* j counter = n */

.Ljloop:
    /* ---- branch-free sign mask: 0 or 0x8000000000000000 ---- */
    mov %r10, %rax
    and %r8, %rax                  /* 0 or half  (m < n always) */
    neg %rax                       /* 0 or -half */
    sar $63, %rax                  /* 0 or -1 */
    shl $63, %rax                  /* 0 or sign bit */
    movq %rax, %xmm4
    punpcklqdq %xmm4, %xmm4        /* both lanes = sign mask */

    /* ---- twiddle address: tw + 16*(m & mask) ---- */
    mov %r10, %rbx
    and %r9, %rbx
    shl $4, %rbx
    add %rsi, %rbx

    /* ---- load x[j] (and advance) ---- */
    movsd (%rdx), %xmm0            /* x_re */
    movsd 8(%rdx), %xmm1           /* x_im */
    addq $16, %rdx

    /* ---- acc_re += x_re*tw_re - x_im*tw_im ---- */
    movsd (%rbx), %xmm2            /* tw_re */
    xorpd %xmm4, %xmm2             /* apply w-sign */
    movsd 8(%rbx), %xmm3           /* tw_im */
    xorpd %xmm4, %xmm3
    mulsd %xmm0, %xmm2             /* x_re*tw_re */
    mulsd %xmm1, %xmm3             /* x_im*tw_im */
    subsd %xmm3, %xmm2
    addsd %xmm2, %xmm6

    /* ---- acc_im += x_re*tw_im + x_im*tw_re ---- */
    movsd (%rbx), %xmm2
    xorpd %xmm4, %xmm2
    movsd 8(%rbx), %xmm3
    xorpd %xmm4, %xmm3
    mulsd %xmm1, %xmm2             /* x_im*tw_re */
    mulsd %xmm0, %xmm3             /* x_re*tw_im */
    addsd %xmm3, %xmm2
    addsd %xmm2, %xmm7

    /* ---- m = (m + k) mod n ; m+n increment < 2n so one sub suffices ---- */
    add %r11, %r10
    cmp %rdi, %r10
    jb .Lnomod
    sub %rdi, %r10
.Lnomod:
    dec %rbp
    jnz .Ljloop

    /* ---- store y[k] ---- */
    movsd %xmm6, (%rcx)
    movsd %xmm7, 8(%rcx)
    addq $16, %rcx

    /* ---- reset accumulators, next k ---- */
    xorpd %xmm6, %xmm6
    xorpd %xmm7, %xmm7
    inc %r11
    cmp %rdi, %r11
    jb .Lkloop

    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size fft, .-fft
