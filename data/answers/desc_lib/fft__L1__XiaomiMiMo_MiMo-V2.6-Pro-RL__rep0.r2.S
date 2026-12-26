/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * Cooley-Tukey decimation-in-time numpy-in-place FFT:
 *   1) copy x into y
 *   2) bit-reverse permute y
 *   3) log2(n) Radix-2 butterfly stages
 *
 * System V:  rdi = n, rsi = tw, rdx = x, rcx = y
 */

        .text
        .p2align 4
        .globl  fft
        .type   fft, @function
fft:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r14              /* r14 = n                   */
        movq    %rcx, %r15              /* r15 = y                   */

        /* ---------------------- n == 1 -------------------------- */
        cmpq    $1, %r14
        jne     .Lcopy
        vmovupd (%rdx), %xmm0
        vmovupd %xmm0, (%r15)
        jmp     .Ldone

        /* ------------- copy x (2n doubles) into y ---------------- */
.Lcopy:
        movq    %r14, %rdi
        shlq    $4, %rdi                /* 16n bytes                 */
        addq    %rdx, %rdi              /* end of x                  */
        movq    %r15, %r8               /* destination cursor        */
.Lcopyloop:
        vmovupd (%rdx), %ymm0
        vmovupd %ymm0, (%r8)
        addq    $32, %rdx
        addq    $32, %r8
        cmpq    %rdi, %rdx
        jb      .Lcopyloop

        /* -------------- in-place bit reversal of y --------------- */
        xorq    %r9, %r9                /* j = 0                     */
        movq    $1, %r11                /* i = 1                     */
.Lbr:
        movq    %r14, %r10
        shrq    $1, %r10                /* m = n/2                   */
.Lbrinner:
        cmpq    %r10, %r9               /* while (j >= m)            */
        jb      .Lbrinnerdone
        subq    %r10, %r9               /* j -= m                    */
        shrq    $1, %r10                /* m >>= 1                   */
        jmp     .Lbrinner
.Lbrinnerdone:
        addq    %r10, %r9               /* j += m                    */
        cmpq    %r9, %r11               /* swap only when i < j      */
        jae     .Lbrnext
        movq    %r11, %r8
        shlq    $4, %r8
        addq    %r15, %r8               /* &y[i]                     */
        movq    %r9, %rax
        shlq    $4, %rax
        addq    %r15, %rax              /* &y[j]                     */
        vmovupd (%r8), %xmm0
        vmovupd (%rax), %xmm1
        vmovupd %xmm1, (%r8)
        vmovupd %xmm0, (%rax)
.Lbrnext:
        incq    %r11
        cmpq    %r14, %r11
        jb      .Lbr

        /* ---------------------------------------------------------
           Radix-2 decimation-in-time stages.
             rbx = len        (2, 4, ..., n)
             r12 = half = len/2
             rax = s   = n/len (twiddle index step)
             r13 = 16*s
             r10 = 32*s
           Butterfly g of a block uses twiddle w(g*s) = tw[g*s],
           and g <= len/2-1 gives g*s <= n/2-s < n/2, so only the
           first half of the w table is ever needed.
        --------------------------------------------------------- */
        movq    %r14, %rax
        shrq    $1, %rax                /* s = n/2  (len = 2)        */
        movq    $2, %rbx                /* len = 2                   */
.Lstage:
        movq    %rbx, %r12
        shrq    $1, %r12                /* half = len/2              */
        movq    %rax, %r13
        shlq    $4, %r13                /* 16s                       */
        leaq    (%r13,%r13), %r10       /* 32s                       */

        xorq    %rdx, %rdx              /* base = 0                  */
.Lblock:
        movq    %rdx, %rdi
        shlq    $4, %rdi
        addq    %r15, %rdi              /* u = &y[base]              */
        movq    %r12, %r8
        shlq    $4, %r8
        addq    %rdi, %r8               /* v = &y[base + half]       */
        movq    %rsi, %r9               /* twiddle ptr, g = 0        */
        movq    %r12, %r11              /* butterflies in this block */

        cmpq    $2, %r11
        jb      .Lone

        /* ---------- two butterflies per iteration (AVX) ---------- */
.Lvec:
        vmovupd     (%rdi), %ymm0                  /* a = (a0,a1)        */
        vmovupd     (%r8),  %ymm1                  /* b = (b0,b1)        */
        vmovupd     (%r9),  %xmm2                  /* (c0,d0)            */
        vmovupd     (%r9,%r13), %xmm3              /* (c1,d1)            */
        vinsertf128 $1, %xmm3, %ymm2, %ymm2        /* (c0,d0,c1,d1)      */
        vpermilpd   $0x00, %ymm1, %ymm3            /* (br,br,br,br)      */
        vpermilpd   $0x0f, %ymm1, %ymm4            /* (bi,bi,bi,bi)      */
        vmulpd      %ymm2, %ymm3, %ymm3            /* (br*c, br*d)       */
        vpermilpd   $0x05, %ymm2, %ymm5            /* (d,c,d,c)          */
        vmulpd      %ymm5, %ymm4, %ymm4            /* (bi*d, bi*c)       */
        vaddsubpd   %ymm4, %ymm3, %ymm3            /* (br*c-bi*d, ...)   */
        vaddpd      %ymm3, %ymm0, %ymm2            /* a + w*b            */
        vsubpd      %ymm3, %ymm0, %ymm4            /* a - w*b            */
        vmovupd     %ymm2, (%rdi)
        vmovupd     %ymm4, (%r8)
        addq    $32, %rdi
        addq    $32, %r8
        addq    %r10, %r9
        subq    $2, %r11
        cmpq    $2, %r11
        jae     .Lvec
        jmp     .Lblockdone

        /* ---------- single butterfly (half == 1) ----------------- */
.Lone:
        vmovupd     (%rdi), %xmm0
        vmovupd     (%r8),  %xmm1
        vmovupd     (%r9),  %xmm2                  /* (c,d)              */
        vpermilpd   $0x00, %xmm1, %xmm3            /* (br,br)            */
        vpermilpd   $0x0f, %xmm1, %xmm4            /* (bi,bi)            */
        vmulpd      %xmm2, %xmm3, %xmm3            /* (br*c, br*d)       */
        vpermilpd   $0x05, %xmm2, %xmm5            /* (d,c)              */
        vmulpd      %xmm5, %xmm4, %xmm4            /* (bi*d, bi*c)       */
        vaddsubpd   %xmm4, %xmm3, %xmm3            /* (br*c-bi*d, ...)   */
        vaddpd      %xmm3, %xmm0, %xmm2            /* a + w*b            */
        vsubpd      %xmm3, %xmm0, %xmm4            /* a - w*b            */
        vmovupd     %xmm2, (%rdi)
        vmovupd     %xmm4, (%r8)

.Lblockdone:
        addq    %rbx, %rdx              /* base += len              */
        cmpq    %r14, %rdx
        jb      .Lblock
        shlq    $1, %rbx                /* len *= 2                 */
        shrq    $1, %rax                /* s    /= 2                */
        cmpq    %r14, %rbx
        jbe     .Lstage

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   fft, .-fft
