/* call-id: 282249 */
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
 * Complex multiply for the twiddle stage is done per 128-bit lane with
 * broadcasts and VADDSUBPD so that t = w*b keeps the interleaved layout:
 *   t_re = wr*br - wi*bi   (from w.re * b  minus  w.im * swap(b))
 *   t_im = wr*bi + wi*br
 *
 * All pointers/offsets are kept in bytes (complex = 16 bytes).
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
    shrq    $1, %r10                /* stride = n/(2h) = n/2 */
    testq   %r10, %r10
    jz      .Ldone                  /* n == 1: nothing to do */
    movq    $1, %r8                 /* h = 1 */
.Lstage:
    cmpq    $1, %r8
    je      .Lh1

    /* -------- vector stage (h >= 2): two butterflies per iteration ----- */
    movq    %r10, %rbx
    shlq    $4, %rbx                /* 16*stride: twiddle byte advance per iter */
    movq    %r10, %r13
    shlq    $3, %r13                /* 8*stride: byte gap tw[m] -> tw[m+1] */
    movq    %r8, %r14
    shlq    $4, %r14                /* half-block byte width = 16*h */
    movq    %rcx, %r12              /* &y[s] as byte pointer, s = 0 */
.Lblock:
    leaq    (%r12,%r14), %rdx       /* &y[s+h] */
    movq    %rsi, %r15              /* twiddle byte pointer (index m*stride) */
    xorl    %eax, %eax              /* byte offset = 16*m (m = 0) */
.Linner:
    vmovupd (%r12,%rax), %ymm1          /* a = y[s+m], y[s+m+1]            */
    vmovupd (%rdx,%rax), %ymm2          /* b = y[s+h+m], y[s+h+m+1]        */
    vmovupd (%r15), %xmm3               /* tw[m*stride]     = (wr, wi)     */
    vmovupd (%r15,%r13), %xmm4          /* tw[(m+1)*stride]                */
    vinsertf128 $1, %xmm4, %ymm3, %ymm3 /* w = (w_m, w_{m+1}) per 128 lane */
    vpermilpd   $0, %ymm3, %ymm5        /* wrb  = (wr, wr, wr2, wr2)       */
    vpermilpd   $5, %ymm3, %ymm4        /* wsw  = (wi, wr, wi2, wr2)       */
    vpermilpd   $0, %ymm4, %ymm4        /* wib  = (wi, wi, wi2, wi2)       */
    vpermilpd   $5, %ymm2, %ymm6        /* bsw  = (bi, br, bi2, br2)       */
    vmulpd  %ymm2, %ymm5, %ymm5         /* x = wrb*b = (wr*br, wr*bi, ...) */
    vmulpd  %ymm6, %ymm4, %ymm4         /* y = wib*bsw = (wi*bi, wi*br, ..)*/
    /*
     * t = (wr*br - wi*bi, wr*bi + wi*br) per complex, one lane each:
     * VADDSUBPD: dst[0] = x[0]-y[0], dst[1] = x[1]+y[1] (dst=ymm3,
     * Intel SRC1=ymm4, SRC2=ymm5).
     */
    vaddsubpd %ymm5, %ymm4, %ymm3
    vsubpd  %ymm3, %ymm1, %ymm2         /* b' = a - t  -> y[s+h+m]   */
    vaddpd  %ymm3, %ymm1, %ymm1         /* a' = a + t  -> y[s+m]     */
    vmovupd %ymm1, (%r12,%rax)
    vmovupd %ymm2, (%rdx,%rax)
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
