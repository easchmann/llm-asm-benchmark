/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * System V ABI:  rdi = n, rsi = tw, rdx = x, rcx = y
 * Complex numbers are stored interleaved (re, im) as doubles.
 *
 * Only SSE2 instructions are used.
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

    /* ---------- Stage 1: bit-reversal permutation ---------- */
    /* y[2*rev(i)] = x[2*i], y[2*rev(i)+1] = x[2*i+1]          */
    xorq    %r8, %r8                /* i = 0                    */
    xorq    %r9, %r9                /* r = rev(i) = 0           */
.Lperm_loop:
    leaq    (%r8,%r8), %rax         /* rax = 2*i                */
    movupd  (%rdx,%rax,8), %xmm0    /* load x[2i], x[2i+1]      */
    leaq    (%r9,%r9), %r10         /* r10 = 2*r                */
    movupd  %xmm0, (%rcx,%r10,8)    /* store y[2r], y[2r+1]     */
    incq    %r8
    cmpq    %rdi, %r8
    jge     .Lperm_done
    /* increment bit-reversed counter r modulo n                */
    movq    %rdi, %r11
    shrq    $1, %r11                /* k = n/2                  */
.Lrev_loop:
    testq   %r11, %r9
    jz      .Lrev_set
    xorq    %r11, %r9               /* clear bit k in r         */
    shrq    $1, %r11
    jmp     .Lrev_loop
.Lrev_set:
    xorq    %r11, %r9               /* set bit k in r           */
    jmp     .Lperm_loop
.Lperm_done:

    /* ---------- Stage 2: butterfly iterations ---------- */
    movq    $2, %r12                /* len = 2                  */
    movq    %rdi, %rbp
    shrq    $1, %rbp                /* step = n/2               */
.Llen_loop:
    cmpq    %rdi, %r12
    jg      .Ldone                  /* while (len <= n)         */
    movq    %r12, %rbx
    shrq    $1, %rbx                /* half = len/2             */
    xorq    %r13, %r13              /* s = 0                    */
.Ls_loop:
    cmpq    %rdi, %r13
    jge     .Ls_done
    xorq    %r14, %r14              /* j = 0                    */
.Lj_loop:
    cmpq    %rbx, %r14
    jge     .Lj_done
    /* twiddle factor: [wr, wi] = tw[2*j*step], tw[2*j*step+1]  */
    movq    %r14, %rax
    imulq   %rbp, %rax              /* rax = j*step             */
    addq    %rax, %rax              /* rax = 2*j*step           */
    movupd  (%rsi,%rax,8), %xmm4    /* xmm4 = [wr, wi]          */
    /* a = &y[2*(s+j)], b = &y[2*(s+j+half)]                    */
    leaq    (%r13,%r14), %r8        /* s+j                      */
    leaq    (%r8,%rbx), %r9         /* s+j+half                 */
    addq    %r8, %r8                /* 2*(s+j)                  */
    addq    %r9, %r9                /* 2*(s+j+half)             */
    movupd  (%rcx,%r8,8), %xmm0     /* a = [ar, ai]             */
    movupd  (%rcx,%r9,8), %xmm1     /* b = [br, bi]             */
    /* t = w*b = [wr*br - wi*bi, wr*bi + wi*br]                 */
    movapd  %xmm4, %xmm2
    mulpd   %xmm1, %xmm2            /* [wr*br, wi*bi]           */
    movapd  %xmm1, %xmm3
    shufpd  $1, %xmm3, %xmm3        /* [bi, br]                 */
    mulpd   %xmm4, %xmm3            /* [wr*bi, wi*br]           */
    movapd  %xmm2, %xmm5
    unpcklpd %xmm3, %xmm5           /* [wr*br, wr*bi]           */
    unpckhpd %xmm3, %xmm2           /* [wi*bi, wi*br]           */
    xorpd   .Lneg_lo(%rip), %xmm2   /* [-wi*bi, wi*br]          */
    addpd   %xmm2, %xmm5            /* t = [tr, ti]             */
    /* butterfly: b' = a - t, a' = a + t                        */
    movapd  %xmm0, %xmm6
    subpd   %xmm5, %xmm6
    addpd   %xmm5, %xmm0
    movupd  %xmm6, (%rcx,%r9,8)     /* store b                  */
    movupd  %xmm0, (%rcx,%r8,8)     /* store a                  */
    incq    %r14
    jmp     .Lj_loop
.Lj_done:
    addq    %r12, %r13              /* s += len                 */
    jmp     .Ls_loop
.Ls_done:
    addq    %r12, %r12              /* len *= 2                 */
    shrq    $1, %rbp                /* step /= 2                */
    jmp     .Llen_loop
.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   fft, .-fft

    .section .rodata
    .align 16
.Lneg_lo:
    .quad   0x8000000000000000      /* sign bit of low double   */
    .quad   0x0000000000000000

    .section .note.GNU-stack,"",@progbits
