/* x86-64 SysV: void fft(long n, const double *tw, const double *x, double *y)
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * Iterative radix-2 decimation-in-time FFT.
 *  - bit-reversal permuted copy of x into y
 *  - log2(n) butterfly stages; stage with half-size h uses tw[i*(n/(2h))]
 *    for i = 0..h-1, which equals w(i*n/(2h)) as defined by the problem.
 * Butterflies: y[p] = a + w*b, y[q] = a - w*b, which realises the +/-
 * sign structure of w(m) for m >= n/2 implicitly.
 */

    .text
    .globl  fft
    .type   fft, @function
fft:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone
    cmpq    $1, %rdi
    jne     .Lbig

    /* n == 1: w(0) = 1 => y[0] = x[0] */
    movupd  (%rdx), %xmm0
    movupd  %xmm0, (%rcx)
    jmp     .Ldone

.Lbig:
    /* ---------- bit-reversal copy: y[rev(j)] = x[j] ---------- */
    xorq    %r8, %r8                /* j   (complex index) */
    xorq    %r9, %r9                /* rev (complex index) */
    movq    %rdi, %r10
    shrq    $1, %r10                /* top bit = n/2 */
.Lbrloop:
    leaq    (%rdx,%r8,8), %rax      /* x + 8*j  */
    movupd  (%rax,%r8,8), %xmm0     /* x + 16*j */
    leaq    (%rcx,%r9,8), %rbx      /* y + 8*rev */
    movupd  %xmm0, (%rbx,%r9,8)     /* y + 16*rev */
    movq    %r10, %r11              /* bit = n/2 */
.Lbrcarry:
    testq   %r11, %r9
    jz      .Lbrset
    xorq    %r11, %r9               /* clear bit, carry down */
    shrq    $1, %r11
    jmp     .Lbrcarry
.Lbrset:
    orq     %r11, %r9
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lbrloop

    /* ---------- butterfly stages ---------- */
    movq    $1, %r12                /* h = 1 */
.Lstage:
    /* step = (n/2) / h   (index stride into tw, in complex units) */
    movq    %rdi, %rax
    shrq    $1, %rax
    xorq    %rdx, %rdx
    divq    %r12
    movq    %rax, %r13              /* step */
    shlq    $4, %r13                /* step in bytes */

    movq    %r12, %r14              /* h */
    leaq    (%r12,%r12), %r12       /* m = 2h */

    xorq    %rbx, %rbx              /* block base (complex index) */
.Lblock:
    leaq    (%rcx,%rbx,8), %r8
    leaq    (%r8,%rbx,8), %r8       /* p = y + 16*base   */
    leaq    (%r8,%r14,8), %r9
    leaq    (%r9,%r14,8), %r9       /* q = p + 16*h      */
    xorq    %rbp, %rbp              /* i = 0 */
    xorq    %r15, %r15              /* tw byte offset */
.Lbfly:
    movupd  (%rsi,%r15), %xmm2      /* w  = (wr, wi) */
    movupd  (%r9), %xmm1            /* b  = (br, bi) */
    movupd  (%r8), %xmm0            /* a             */
    movapd  %xmm2, %xmm3
    unpcklpd %xmm3, %xmm3           /* (wr, wr) */
    unpckhpd %xmm2, %xmm2           /* (wi, wi) */
    movapd  %xmm1, %xmm4
    shufpd  $1, %xmm4, %xmm4        /* (bi, br) */
    mulpd   %xmm1, %xmm3            /* (wr*br, wr*bi) */
    mulpd   %xmm4, %xmm2            /* (wi*bi, wi*br) */
    addsubpd %xmm2, %xmm3           /* t = (wr*br-wi*bi, wr*bi+wi*br) */
    movapd  %xmm0, %xmm5
    addpd   %xmm3, %xmm5            /* a + t */
    subpd   %xmm3, %xmm0            /* a - t */
    movupd  %xmm5, (%r8)
    movupd  %xmm0, (%r9)
    addq    $16, %r8
    addq    $16, %r9
    addq    %r13, %r15
    incq    %rbp
    cmpq    %r14, %rbp
    jb      .Lbfly

    addq    %r12, %rbx
    cmpq    %rdi, %rbx
    jb      .Lblock

    cmpq    %rdi, %r12
    jb      .Lstage

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
