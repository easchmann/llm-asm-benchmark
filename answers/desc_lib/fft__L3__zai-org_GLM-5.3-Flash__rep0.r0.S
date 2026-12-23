/* fft.S — iterative radix-2 DIT FFT, GNU assembler, AT&T syntax, x86-64 SysV.
 *
 * void fft(long n, const double *tw, const double *x, double *y)
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * Algorithm:
 *   1. Bit-reversal copy x -> y (x is read-only, y is the working buffer).
 *   2. Iterative Cooley-Tukey butterflies in place on y.
 *      Stage with half-block length len uses twiddle tw[k * (n/(2*len))],
 *      k = 0 .. len-1; the twiddle stride halves every stage.
 */

    .text
    .globl  fft
    .p2align 4
    .type   fft, @function
fft:
    /* n == 1: plain copy, no twiddles */
    cmpq    $1, %rdi
    jne     .Lstart
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)
    ret

.Lstart:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* --- compute log2(n) into r8 --- */
    movq    %rdi, %rax
    xorl    %r8d, %r8d
.Llog:
    shrq    $1, %rax
    jz      .Llogdone
    incl    %r8d
    jmp     .Llog
.Llogdone:

    /* --- bit-reversed copy: y[rev(j)] = x[j], complex index units --- */
    xorl    %r9d, %r9d              /* r9 = j = 0 */
.Lrev:
    cmpq    %rdi, %r9
    jae     .Lrevdone
    movq    %r9, %rax               /* rax = t = j  */
    xorl    %r10d, %r10d            /* r10 = rev = 0 */
    movl    %r8d, %r11d             /* bit count */
.Lrevbits:
    shrq    $1, %rax                /* CF = lowest bit of t */
    adcq    %r10, %r10              /* rev = rev*2 + CF */
    decl    %r11d
    jnz     .Lrevbits
    /* rax (== t) is now 0 with correct value? No: rax was shifted to 0,
       so recompute byte offsets: use rax as j offset, r10 as rev offset */
    movq    %r9, %rax
    shlq    $4, %rax                /* 16*j bytes  (source complex j) */
    shlq    $4, %r10                /* 16*rev bytes (dest complex rev) */
    movsd   (%rdx,%rax), %xmm0      /* x[j].re */
    movsd   8(%rdx,%rax), %xmm1     /* x[j].im */
    movsd   %xmm0, (%rcx,%r10)
    movsd   %xmm1, 8(%rcx,%r10)
    incq    %r9
    jmp     .Lrev
.Lrevdone:

    /* --- iterative DIT butterflies on y --- */
    /* rbx = len (half block, complex), r12 = twiddle index stride = n/(2*len)
       r13 = &y[i+k] (a), r14 = &y[i+k+len] (b), r15 = &tw[k*stride]
       r9  = remaining blocks, r11 = remaining k, rax scratch            */
    movq    %rdi, %r12
    shrq    $1, %r12                /* stride = n/2 for len = 1 */
    movq    $1, %rbx                /* len = 1 */

.Lstage:
    movq    %r12, %r9               /* number of blocks = n/(2*len) = stride */
    movq    %rcx, %r13              /* first block: a = &y[0] */
.Lblk:
    movq    %r13, %r14
    movq    %rbx, %rax
    shlq    $4, %rax                /* 16*len bytes */
    addq    %rax, %r14              /* b = a + len complex */
    movq    %rsi, %r15              /* w = &tw[0] */
    movq    %rbx, %r11              /* k = len iterations */
.Lin:
    /* load a, b, w (scalar doubles) */
    movsd   (%r13), %xmm0           /* ar */
    movsd   8(%r13), %xmm1          /* ai */
    movsd   (%r14), %xmm2           /* br */
    movsd   8(%r14), %xmm3          /* bi */
    movsd   (%r15), %xmm4           /* wr */
    movsd   8(%r15), %xmm5          /* wi */

    /* t = w * b :  tr = br*wr - bi*wi ;  ti = br*wi + bi*wr */
    movapd  %xmm2, %xmm6
    mulsd   %xmm4, %xmm6            /* br*wr */
    movapd  %xmm3, %xmm7
    mulsd   %xmm5, %xmm7            /* bi*wi */
    subsd   %xmm7, %xmm6            /* xmm6 = tr */
    movapd  %xmm2, %xmm8
    mulsd   %xmm5, %xmm8            /* br*wi */
    mulsd   %xmm4, %xmm7            /* bi*wr */
    addsd   %xmm8, %xmm7            /* xmm7 = ti */

    /* b' = a - t ;  a' = a + t   (both from original a) */
    movapd  %xmm0, %xmm8
    subsd   %xmm6, %xmm8
    movsd   %xmm8, (%r14)           /* b.re = ar - tr */
    movapd  %xmm0, %xmm8
    subsd   %xmm7, %xmm8
    movsd   %xmm8, 8(%r14)          /* b.im = ai - ti */
    addsd   %xmm6, %xmm0
    addsd   %xmm7, %xmm1
    movsd   %xmm0, (%r13)           /* a.re = ar + tr */
    movsd   %xmm1, 8(%r13)          /* a.im = ai + ti */

    /* advance a, b, w */
    addq    $16, %r13
    addq    $16, %r14
    movq    %r12, %rax
    shlq    $3, %rax                /* 8*stride bytes in tw */
    addq    %rax, %r15
    decq    %r11
    jnz     .Lin

    /* next block: skip the b-part of this block */
    movq    %rbx, %rax
    shlq    $4, %rax
    addq    %rax, %r13
    decq    %r9
    jnz     .Lblk

    shrq    $1, %r12                /* twiddle stride halves each stage */
    shlq    $1, %rbx                /* len doubles each stage */
    cmpq    %rdi, %rbx
    jb      .Lstage

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   fft, . - fft
