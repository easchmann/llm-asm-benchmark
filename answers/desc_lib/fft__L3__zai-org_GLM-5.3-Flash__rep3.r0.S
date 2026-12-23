/* call-id: 933957 */
    .text
    .balign 16
    .globl  fft
    .type   fft, @function

/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * Radix-2 decimation-in-time iterative FFT.
 *  1) Bit-reversed copy of x into y.
 *  2) Butterfly stages h = 1, 2, 4, ..., n/2.  Butterfly (s, m) uses
 *     w = tw[m * n/(2h)] = e^(-2*pi*i*m/(2h)).
 *
 * flop registers (System V): %rdi = n, %rsi = tw, %rdx = x, %rcx = y
 */
fft:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* sign mask: negate odd elements (imaginary parts of elementwise products) */
    vmovupd .Lsignmask(%rip), %ymm0

    /* ---------------- bit-reversed permutation: x -> y ---------------- */
    xorl    %r8d, %r8d          /* i (natural index)      */
    xorl    %r9d, %r9d          /* rev (reversed index)   */
.Lbrev:
    vmovupd (%rdx,%r8,16), %xmm1
    vmovupd %xmm1, (%rcx,%r9,16)
    incq    %r8
    cmpq    %rdi, %r8
    jae     .Lbrev_done
    /* advance rev as a bit-reversed counter */
    movq    %rdi, %r10
    shrq    $1, %r10
.Lbinc:
    xorq    %r10, %r9
    testq   %r10, %r9
    jnz     .Lbrev              /* bit became 1: no carry */
    shrq    $1, %r10
    jmp     .Lbinc
.Lbrev_done:

    /* ---------------- iterative radix-2 DIT butterflies ---------------- */
    movq    $1, %r8             /* h = 1                    */
    movq    %rdi, %r10
    shrq    $1, %r10            /* stride = n/(2h) = n/2    */
    testq   %r10, %r10
    jz      .Ldone              /* n == 1: nothing to do    */
.Lstage:
    movq    %r10, %rbx
    shlq    $5, %rbx            /* tw byte advance per vector iteration */
    cmpq    $1, %r8
    je      .Lh1

    /* -------- vector stage (h >= 2): two butterflies per iteration ----- */
    xorl    %r11d, %r11d        /* s = 0 */
.Lblock:
    leaq    (%rcx,%r11,16), %r12        /* &y[s]            */
    leaq    (%r12,%r8,16), %r13         /* &y[s+h]          */
    movq    %rsi, %r15                  /* &tw[m*stride]    */
    xorl    %eax, %eax                  /* m = 0            */
.Linner:
    vmovupd (%r12,%rax,16), %ymm1       /* a = y[s+m], y[s+m+1]      */
    vmovupd (%r13,%rax,16), %ymm2       /* b = y[s+h+m], y[s+h+m+1]  */
    vmovupd (%r15), %xmm3               /* tw[m*stride]              */
    vmovupd 16(%r15), %xmm4             /* tw[(m+1)*stride]          */
    vinsertf128 $1, %xmm4, %ymm3, %ymm3 /* w = (w_m, w_{m+1})        */
    vpermilpd   $0x05, %ymm3, %ymm4     /* wsw = swap re/im per lane */
    vmulpd  %ymm3, %ymm1, %ymm5         /* p = w*b : (wr*br, wi*bi)  */
    vmulpd  %ymm4, %ymm1, %ymm6         /* q = wsw*b: (wi*br, wr*bi) */
    vxorpd  %ymm0, %ymm5, %ymm5         /* p = (wr*br, -wi*bi)       */
    vhaddpd %ymm5, %ymm6, %ymm5         /* t = (wr*br-wi*bi, wi*br+wr*bi) */
    vsubpd  %ymm5, %ymm1, %ymm2         /* b <- a - t                */
    vaddpd  %ymm5, %ymm1, %ymm1         /* a <- a + t                */
    vmovupd %ymm1, (%r12,%rax,16)
    vmovupd %ymm2, (%r13,%rax,16)
    addq    %rbx, %r15                  /* next pair of twiddles     */
    addq    $2, %rax
    cmpq    %r8, %rax
    jb      .Linner
    addq    %r8, %r11
    addq    %r8, %r11           /* s += 2h */
    cmpq    %rdi, %r11
    jb      .Lblock
    jmp     .Ladv

    /* ------ first stage (h == 1): twiddle is 1, plain butterflies ------ */
.Lh1:
    xorl    %r11d, %r11d
.Lsb:
    leaq    (%rcx,%r11,16), %r12
    vmovupd (%r12), %xmm1
    vmovupd 16(%r12), %xmm2
    vsubpd  %xmm2, %xmm1, %xmm4    /* y[s+1] = a - b */
    vaddpd  %xmm2, %xmm1, %xmm1    /* y[s]   = a + b */
    vmovupd %xmm1, (%r12)
    vmovupd %xmm4, 16(%r12)
    addq    $2, %r11
    cmpq    %rdi, %r11
    jb      .Lsb

.Ladv:
    addq    %r8, %r8           /* h *= 2       */
    shrq    $1, %r10           /* stride /= 2  */
    jnz     .Lstage
.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   fft, .-fft

    .section .rodata
    .balign 32
.Lsignmask:
    .double 0.0
    .double -0.0
    .double 0.0
    .double -0.0
