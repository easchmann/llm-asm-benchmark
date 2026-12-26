/*
 * fft.S — iterative radix-2 decimation-in-time FFT (SSE2, AT&T syntax, SysV x86-64)
 *
 * void fft(long n, const double *tw, const double *x, const double *y)
 *   n:     number of complex points (power of two, >= 1)
 *   tw:    n/2 complex twiddles (complex m = tw[2m], tw[2m+1]); w(m) = tw[m]
 *          for m < n/2 and -tw[m - n/2] for m >= n/2
 *   x:     input (n complex, interleaved re/im)
 *   y:     output, y[k] = sum_j x[j] * w(j*k mod n)
 *
 * Algorithm: bit-reversal copy x -> y, then in-place Cooley-Tukey stages.
 * Stage with half-length "len" uses twiddle tw[j * (n/(2*len))], which by
 * the definition of w equals the required size-(2*len) root power.
 *
 * Register usage:
 *   rbx = n        r12 = y        rbp = tw        rsi holds tw on entry
 *   rdx = x on entry (only used for the bit-reversal copy)
 *   r13 = len (half block)        r14 = step = n/(2*len)
 *   r15 = base (block start index)  r10 = j  (inner counters / scratch)
 */
    .text
    .p2align 4
    .globl  fft
    .type   fft, @function
fft:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx              /* rbx = n */
    movq    %rcx, %r12              /* r12 = y */
    movq    %rsi, %rbp              /* rbp = tw  (was missing before: crash) */

    cmpq    $1, %rbx
    jne     .Lbitrev
    /* n == 1: y[0] = x[0], y[1] = x[1] */
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   %xmm0, (%r12)
    movsd   %xmm1, 8(%r12)
    jmp     .Lout

/* ---- bit-reversal permutation copy: x[i] -> y[bitrev(i)] ---- */
.Lbitrev:
    xorl    %r8d, %r8d              /* r8  = i */
    xorl    %r9d, %r9d              /* r9  = rev (bit-reversed counter) */
.Lbrev_loop:
    movq    %r9, %rax
    shlq    $4, %rax                /* byte offset 16*rev */
    movq    %r8, %rcx
    shlq    $4, %rcx                /* byte offset 16*i */
    movupd  (%rdx,%rcx), %xmm0
    movupd  %xmm0, (%r12,%rax)

    /* increment rev as an MSB-first binary counter */
    movq    %rbx, %r10
    shrq    $1, %r10                /* r10 = mask = n>>1 */
.Lbrev_carry:
    testq   %r10, %r9
    jz      .Lbrev_set
    xorq    %r10, %r9               /* clear this bit */
    shrq    $1, %r10
    jmp     .Lbrev_carry
.Lbrev_set:
    orq     %r10, %r9               /* set first clear bit */
    incq    %r8
    cmpq    %rbx, %r8
    jb      .Lbrev_loop

/* ---- Cooley-Tukey butterflies (in place on y) ---- */
    movq    $1, %r13                /* r13 = len (half block) */
    movq    %rbx, %r14
    shrq    $1, %r14                /* r14 = step = n/(2*len) */

.Lstage:
    cmpq    %rbx, %r13
    jae     .Lout
    xorl    %r15d, %r15d            /* r15 = base */
.Lblock:
    xorl    %r10d, %r10d            /* r10 = j */
.Ljloop:
    movq    %r15, %rax
    addq    %r10, %rax              /* p = base + j */
    shlq    $4, %rax                /* rax = 16*p */
    movq    %r13, %rcx
    shlq    $4, %rcx                /* rcx = 16*len */
    movq    %rax, %r11
    addq    %rcx, %r11              /* r11 = 16*(p + len) */
    movq    %r10, %rdx
    imulq   %r14, %rdx              /* j*step */
    shlq    $4, %rdx                /* rdx = byte offset of twiddle */

    movupd  (%r12,%rax), %xmm0      /* a = (ar, ai) */
    movupd  (%r12,%r11), %xmm2      /* b = (br, bi) */
    movupd  (%rbp,%rdx), %xmm4      /* t = (tr, ti) */

    /* b' = b * t = (br*tr - bi*ti, bi*tr + br*ti) */
    movapd  %xmm4, %xmm5
    shufpd  $1, %xmm5, %xmm5        /* (ti, tr) */
    movapd  %xmm2, %xmm6
    mulpd   %xmm4, %xmm2            /* (br*tr, bi*ti) */
    mulpd   %xmm5, %xmm6            /* (br*ti, bi*tr) */
    movapd  %xmm2, %xmm7
    shufpd  $1, %xmm7, %xmm7        /* (bi*ti, br*tr) */
    subpd   %xmm7, %xmm2            /* lane0 = br*tr - bi*ti */
    movapd  %xmm6, %xmm7
    shufpd  $1, %xmm7, %xmm7        /* (bi*tr, br*ti) */
    addpd   %xmm7, %xmm6            /* lane0 = bi*tr + br*ti */
    unpcklpd %xmm6, %xmm2           /* xmm2 = (b'.re, b'.im) */

    /* y[p] = a + b' ; y[q] = a - b' */
    movapd  %xmm0, %xmm1
    addpd   %xmm2, %xmm0
    subpd   %xmm2, %xmm1
    movupd  %xmm0, (%r12,%rax)
    movupd  %xmm1, (%r12,%r11)

    incq    %r10
    cmpq    %r13, %r10
    jb      .Ljloop

    addq    %r13, %r15
    addq    %r13, %r15              /* base += 2*len */
    cmpq    %rbx, %r15
    jb      .Lblock

    addq    %r13, %r13              /* len *= 2 */
    shrq    $1, %r14                /* step /= 2 */
    jmp     .Lstage

.Lout:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   fft, .-fft
