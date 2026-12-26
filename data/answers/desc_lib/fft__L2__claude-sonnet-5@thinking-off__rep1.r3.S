/* fft.S
 * void fft(long n, const double *tw, const double *x, double *y)
 * x86-64 Linux, SysV ABI, AT&T syntax, GAS
 *
 * Recursive radix-2 decimation-in-time FFT.
 *
 * Internal helper fft_rec(n, tw, tw_stride, x, x_stride, y)
 *   n          - number of complex points for this sub-problem (power of 2)
 *   tw         - base pointer into the twiddle table for the top-level problem
 *   tw_stride  - stride (in twiddle entries) so twiddle factor m is at tw + m*tw_stride
 *   x          - pointer to first complex sample of this sub-problem
 *   x_stride   - stride (in complex-number units) between consecutive samples
 *   y          - output pointer (contiguous n complex numbers)
 *
 * Recurrence:
 *   fft_rec(n, tw, tws, x, xs, y):
 *     if n == 1: y[0] = x[0]; return
 *     fft_rec(n/2, tw, 2*tws, x,    2*xs, y)
 *     fft_rec(n/2, tw, 2*tws, x+xs, 2*xs, y + n/2)
 *     for k in 0 .. n/2 - 1:
 *       E = y[k]; O = y[k + n/2]; T = tw[k*tws] * O
 *       y[k] = E+T; y[k+n/2] = E-T
 *
 * Complex numbers are 16 bytes: real at offset 0, imag at offset 8.
 */

    .text
    .globl fft
    .type fft, @function

    .type fft_rec, @function
fft_rec:
    /* rdi = n, rsi = tw, rdx = tw_stride, rcx = x, r8 = x_stride, r9 = y */
    cmpq    $1, %rdi
    jne     .Lrec_general

    movupd  (%rcx), %xmm0
    movupd  %xmm0, (%r9)
    ret

.Lrec_general:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    subq    $8, %rsp          /* keep stack 16-byte aligned (6 pushes = even) */

    movq    %rdi, %rbx        /* n */
    movq    %rsi, %r12        /* tw */
    movq    %rdx, %r13        /* tw_stride */
    movq    %rcx, %r14        /* x */
    movq    %r8,  %r15        /* x_stride */
    movq    %r9,  %rbp        /* y */

    movq    %rbx, %rax
    sarq    $1, %rax          /* n/2 */
    movq    %rax, (%rsp)      /* save n/2 on stack */

    /* even part: fft_rec(n/2, tw, 2*tws, x, 2*xs, y) */
    movq    %rax, %rdi
    movq    %r12, %rsi
    movq    %r13, %rdx
    addq    %rdx, %rdx
    movq    %r14, %rcx
    movq    %r15, %r8
    addq    %r8, %r8
    movq    %rbp, %r9
    call    fft_rec

    /* odd part: fft_rec(n/2, tw, 2*tws, x+xs, 2*xs, y+n/2) */
    movq    %r15, %rax
    shlq    $4, %rax
    leaq    (%r14, %rax), %rcx   /* x + xs*16 */

    movq    (%rsp), %rax         /* n/2 */
    movq    %rax, %rdi
    movq    %r12, %rsi
    movq    %r13, %rdx
    addq    %rdx, %rdx
    movq    %r15, %r8
    addq    %r8, %r8
    movq    %rax, %r9
    shlq    $4, %r9
    addq    %rbp, %r9
    call    fft_rec

    movq    (%rsp), %rax          /* n/2, loop bound */

    /* combine step */
    xorq    %rcx, %rcx            /* k = 0 */
    movq    %rax, %r11
    shlq    $4, %r11              /* (n/2)*16 byte offset */

    movq    %rbp, %r9             /* pointer to y[k] */
    leaq    (%rbp, %r11), %r10    /* pointer to y[k+n/2] */

.Lcombine_loop:
    cmpq    %rax, %rcx
    jge     .Lcombine_done

    movupd  (%r9), %xmm0           /* E: real, imag */
    movupd  (%r10), %xmm1          /* O: real, imag */

    movq    %rcx, %rsi
    imulq   %r13, %rsi             /* k * tw_stride */
    shlq    $4, %rsi
    leaq    (%r12, %rsi), %rsi
    movupd  (%rsi), %xmm2          /* TW: real, imag */

    /* complex multiply T = TW * O */
    movddup %xmm2, %xmm3           /* twr, twr */
    movapd  %xmm2, %xmm4
    unpckhpd %xmm4, %xmm4          /* twi, twi */

    movapd  %xmm1, %xmm5           /* O */
    movapd  %xmm1, %xmm6
    shufpd  $1, %xmm6, %xmm6       /* Oi, Or */

    mulpd   %xmm3, %xmm5           /* twr*Or, twr*Oi */
    mulpd   %xmm4, %xmm6           /* twi*Oi, twi*Or */

    /* real = low(xmm5) - low(xmm6); imag = high(xmm5) + high(xmm6) */
    movapd  %xmm5, %xmm7
    subsd   %xmm6, %xmm7           /* xmm7 low = T.real */

    movapd  %xmm5, %xmm8
    unpckhpd %xmm5, %xmm8          /* twr*Oi, twr*Oi */
    movapd  %xmm6, %xmm9
    unpckhpd %xmm6, %xmm9          /* twi*Or, twi*Or */
    addsd   %xmm9, %xmm8           /* xmm8 low = T.imag */

    unpcklpd %xmm8, %xmm7          /* xmm7 = T.real, T.imag */

    movapd  %xmm0, %xmm10
    addpd   %xmm7, %xmm10          /* E + T */
    movapd  %xmm0, %xmm11
    subpd   %xmm7, %xmm11          /* E - T */

    movupd  %xmm10, (%r9)
    movupd  %xmm11, (%r10)

    addq    $16, %r9
    addq    $16, %r10
    incq    %rcx
    jmp     .Lcombine_loop

.Lcombine_done:
    addq    $8, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size fft_rec, . - fft_rec

/* ---------------------------------------------------------------------
 * fft - exported entry point
 *   void fft(long n, const double *tw, const double *x, double *y)
 * --------------------------------------------------------------------- */
fft:
    /* incoming: rdi = n, rsi = tw, rdx = x, rcx = y */
    /* need:     rdi = n, rsi = tw, rdx = tw_stride, rcx = x, r8 = x_stride, r9 = y */
    movq    %rdx, %r10        /* save x */
    movq    %rcx, %r9         /* y */
    movq    %r10, %rcx        /* x */
    movq    $1, %r8           /* x_stride = 1 */
    movq    $1, %rdx          /* tw_stride = 1 */
    jmp     fft_rec

    .size fft, . - fft
