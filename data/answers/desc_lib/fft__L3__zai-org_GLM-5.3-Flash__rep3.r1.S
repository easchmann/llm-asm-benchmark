/* call-id: 441858 */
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
 * All pointers/offsets are kept in bytes (complex = 16 bytes) so that no
 * scale factor of 16 is ever needed in a memory operand.
 *
 * Register map (System V): %rdi = n, %rsi = tw, %rdx = x, %rcx = y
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
    movq    %rdi, %rax
    shlq    $4, %rax                /* 16*n bytes */
    leaq    (%rdx,%rax), %r10       /* one-past-end byte pointer of x */
    leaq    (%rcx,%rax), %r11       /* one-past-end byte pointer of y */
    movq    %rdx, %r8               /* px = x + 16*i  */
    movq    %rcx, %r12              /* py = y + 16*rev */
    xorl    %r9d, %r9d              /* rev = 0 */
.Lbrev:
    vmovupd (%r8), %xmm1
    vmovupd %xmm1, (%r12)
    addq    $16, %r8
    cmpq    %r10, %r8
    jae     .Lbrev_done
    /* advance rev as a bit-reversed counter */
    movq    %rdi, %r13
    shrq    $1, %r13                /* mask = n/2 */
.Lbinc:
    xorq    %r13, %r9
    testq   %r13, %r9
    jnz     1f                      /* bit became 1: no carry */
    shrq    $1, %r13
    jmp     .Lbinc
1:
    movq    %r9, %rax
    shlq    $4, %rax
    leaq    (%rcx,%rax), %r12       /* py = y + 16*rev */
    jmp     .Lbrev
.Lbrev_done:

    /* ---------------- iterative radix-2 DIT butterflies ---------------- */
    movq    %rdi, %r10
    shrq    $1, %r10                /* stride = n/(2h) = n/2    */
    testq   %r10, %r10
    jz      .Ldone                  /* n == 1: nothing to do    */
    movq    $1, %r8                 /* h = 1                    */
.Lstage:
    movq    %r10, %rbx
    shlq    $5, %rbx                /* tw byte advance per vector iteration */
    cmpq    $1, %r8
    je      .Lh1

    /* -------- vector stage (h >= 2): two butterflies per iteration ----- */
    movq    %r8, %r14
    shlq    $4, %r14                /* half-block byte width = 16*h */
    movq    %rcx, %r12              /* &y[s] as byte pointer, s = 0 */
.Lblock:
    movq    %r12, %r13
    addq    %r14, %r13              /* &y[s+h]                        */
    movq    %rsi, %r15              /* &tw[m*stride]                  */
    xorl    %eax, %eax              /* byte offset = 16*m (m = 0)     */
.Linner:
    vmovupd (%r12,%rax), %ymm1          /* a = y[s+m], y[s+m+1]      */
    vmovupd (%r13,%rax), %ymm2          /* b = y[s+h+m], y[s+h+m+1]  */
    vmovupd (%r15), %xmm3               /* tw[m*stride]              */
    vmovupd 16(%r15), %xmm4             /* tw[(m+1)*stride]          */
    vinsertf128 $1, %xmm4, %ymm3, %ymm3 /* w = (w_m, w_{m+1})        */
    vpermilpd   $0x05, %ymm3, %ymm4     /* wsw = swap re/im per lane */
    vmulpd  %ymm3, %ymm1, %ymm5         /* p = w*b : (wr*br, wi*bi)  */
    vmulpd  %ymm4, %ymm1, %ymm6         /* q = wsw*b: (wi*br, wr*bi) */
    vxorpd  %ymm0, %ymm5, %ymm5         /* p = (wr*br, -wi*bi)       */
    /* t = (Re: wr*br - wi*bi | Im: wi*br + wr*bi) */
    vhaddpd %ymm6, %ymm5, %ymm5         /* t = (hadd(p), hadd(q))    */
    vsubpd  %ymm5, %ymm1, %ymm2         /* b <- a - t                */
    vaddpd  %ymm5, %ymm1, %ymm1         /* a <- a + t                */
    vmovupd %ymm1, (%r12,%rax)
    vmovupd %ymm2, (%r13,%rax)
    addq    %rbx, %r15                  /* next pair of twiddles     */
    addq    $32, %rax                   /* m += 2                    */
    cmpq    %r14, %rax
    jb      .Linner
    addq    %r14, %r12
    addq    %r14, %r12                  /* s += 2h (in bytes)        */
    cmpq    %r11, %r12
    jb      .Lblock
    jmp     .Ladv

    /* ------ first stage (h == 1): twiddle is 1, plain butterflies ------ */
.Lh1:
    movq    %rcx, %r12
.Lsb:
    vmovupd (%r12), %xmm1
    vmovupd 16(%r12), %xmm2
    vsubpd  %xmm2, %xmm1, %xmm4    /* y[s+1] = a - b */
    vaddpd  %xmm2, %xmm1, %xmm1    /* y[s]   = a + b */
    vmovupd %xmm1, (%r12)
    vmovupd %xmm4, 16(%r12)
    addq    $32, %r12
    cmpq    %r11, %r12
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
