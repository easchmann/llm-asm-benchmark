        .text
        .globl  fft
        .type   fft, @function

/*
 * void fft(long n, const double *tw, const double *x, double *y);
 *
 * Radix-2 decimation-in-time Cooley-Tukey FFT.
 *
 *   w(m) =  tw[m]          for 0   <= m < n/2
 *   w(m) = -tw[m - n/2]    for n/2 <= m < n     (w(0) = 1 when n == 1)
 *
 *   y[k] = sum_j x[j] * w(j*k mod n)
 *
 * The DIT butterflies need the values w(j * n/len) with j < len/2, hence the
 * index is always < n/2, so only ordinary table entries tw[m] are ever read.
 *
 * Register usage:
 *   r12 = n, r13 = tw, r15 = y            (r14 = x only during the copy)
 *   r8  = len, r9 = half = len/2
 *   rax = twiddle stride (bytes) = 16 * n/len
 *   r10 = block stride (bytes)   = 16 * len
 *   rbx = 16 * n (total byte size of y)
 *   rdx = current block offset, rcx = twiddle pointer, r11 = loop counter
 *   rdi/rsi = pointers to the a[] and b[] halves of a butterfly group
 */

fft:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* n  */
        movq    %rsi, %r13              /* tw */
        movq    %rdx, %r14              /* x  */
        movq    %rcx, %r15              /* y  */

        /* ---------- 1. bit-reversal copies: y[i] = x[bitrev(i)] ------- */
        xorl    %r8d, %r8d              /* i = 0                        */
        xorl    %r9d, %r9d              /* j = bitrev(i)                */
.Lbr:
        leaq    (%r9,%r9), %rax         /* 2*j  (complex -> double idx) */
        leaq    (%r8,%r8), %rdx
        vmovupd (%r14,%rax,8), %xmm0    /* x[j] = (re, im)              */
        vmovupd %xmm0, (%r15,%rdx,8)    /* y[i] = x[j]                  */

        /* advance j to bitrev(i+1) */
        movq    %r12, %rax
        shrq    %rax                    /* m = n/2                      */
.Lbrstep:
        cmpq    %rax, %r9
        jb      .Lbrstep_done           /* j < m: finished              */
        subq    %rax, %r9               /* j -= m                       */
        shrq    %rax                    /* m >>= 1                      */
        jnz     .Lbrstep
.Lbrstep_done:
        addq    %rax, %r9               /* j += m                       */
        incq    %r8
        cmpq    %r12, %r8
        jb      .Lbr

        /* ---------- 2. in-place DIT butterfly stages ----------------- */
        movl    $2, %r8d                /* len = 2                      */
        movq    %r12, %rax
        shlq    $3, %rax                /* twStride  = 16*(n/2) = 8*n   */
        movl    $32, %r10d              /* blkStride = 16*len           */
        movq    %r12, %rbx
        shlq    $4, %rbx                /* total     = 16*n             */

.Lstage:
        cmpq    %r12, %r8
        ja      .Ldone                  /* len > n -> finished          */
        movq    %r8, %r9
        shrq    %r9                     /* half = len/2                 */
        xorl    %edx, %edx              /* block offset                 */

.Lbase:
        leaq    (%r15,%rdx), %rdi       /* pa = &y[base]                */
        movq    %r9, %rsi
        shlq    $4, %rsi
        addq    %rdi, %rsi              /* pb = &y[base + half]         */
        movq    %r13, %rcx              /* g  = tw                      */
        cmpl    $4, %r9d
        jb      .Lsc_setup

        /* ---- 4 butterflies per iteration (4 complex numbers / ymm) -- */
        movq    %r9, %r11
        shrq    $2, %r11                /* count = half/4               */
.Lvec:
        vmovupd (%rdi), %ymm0           /* A = a0..a3                   */
        vmovupd (%rsi), %ymm1           /* B = b0..b3                   */

        /* gather w0..w3 (twiddle indices are strided by twStride)      */
        vmovupd (%rcx), %xmm2           /* w0                           */
        leaq    (%rcx,%rax), %rbp
        vmovupd (%rbp), %xmm3           /* w1                           */
        leaq    (%rcx,%rax,2), %r14
        vmovupd (%r14), %xmm4           /* w2                           */
        leaq    (%r14,%rax), %rbp
        vmovupd (%rbp), %xmm5           /* w3                           */
        leaq    (%rcx,%rax,4), %rcx

        vinsertf128 $1, %xmm3, %ymm2, %ymm6
        vinsertf128 $1, %xmm5, %ymm4, %ymm7
        vperm2f128  $0x30, %ymm7, %ymm6, %ymm2   /* W = w0|w1|w2|w3    */

        /* T = B * W  (complex multiply)                                */
        vmulpd  %ymm2, %ymm1, %ymm3     /* P      = (br*wr, bi*wi)      */
        vshufpd $0x5, %ymm3, %ymm3, %ymm4
        vsubpd  %ymm4, %ymm3, %ymm3     /* D      = (Re, -Re)           */
        vshufpd $0x5, %ymm1, %ymm1, %ymm5
        vmulpd  %ymm2, %ymm5, %ymm5     /* B'*W   = (bi*wr, br*wi)      */
        vshufpd $0x5, %ymm5, %ymm5, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5     /* S      = (Im, Im)            */
        vblendpd $0x0a, %ymm5, %ymm3, %ymm7   /* T = (Re, Im)          */

        vaddpd  %ymm7, %ymm0, %ymm3     /* a + T                        */
        vsubpd  %ymm7, %ymm0, %ymm4     /* a - T                        */
        vmovupd %ymm3, (%rdi)
        vmovupd %ymm4, (%rsi)

        addq    $64, %rdi
        addq    $64, %rsi
        decq    %r11
        jnz     .Lvec
        jmp     .Lbase_nxt

        /* ---- scalar path (used when half < 4, i.e. len = 2 or 4) ---- */
.Lsc_setup:
        movq    %r9, %r11               /* count = half (1 or 2)       */
.Lsc:
        vmovupd (%rsi), %xmm1           /* b                           */
        vmovupd (%rcx), %xmm2           /* w                           */
        vmulpd  %xmm2, %xmm1, %xmm3
        vshufpd $1, %xmm3, %xmm3, %xmm4
        vsubpd  %xmm4, %xmm3, %xmm3     /* (Re, -Re)                   */
        vshufpd $1, %xmm1, %xmm1, %xmm5
        vmulpd  %xmm2, %xmm5, %xmm5
        vshufpd $1, %xmm5, %xmm5, %xmm6
        vaddpd  %xmm6, %xmm5, %xmm5     /* (Im, Im)                    */
        vblendpd $2, %xmm5, %xmm3, %xmm1  /* T = b * w                 */
        vmovupd (%rdi), %xmm0           /* a                           */
        vaddpd  %xmm1, %xmm0, %xmm3
        vsubpd  %xmm1, %xmm0, %xmm4
        vmovupd %xmm3, (%rdi)
        vmovupd %xmm4, (%rsi)
        addq    $16, %rdi
        addq    $16, %rsi
        leaq    (%rcx,%rax), %rcx       /* next twiddle                */
        decq    %r11
        jnz     .Lsc

.Lbase_nxt:
        addq    %r10, %rdx
        cmpq    %rbx, %rdx
        jb      .Lbase

        shlq    %r8                     /* len      *= 2               */
        shrq    %rax                    /* twStride /= 2               */
        shlq    %r10                    /* blkStride*= 2               */
        jmp     .Lstage

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   fft, .-fft
        .section .note.GNU-stack,"",@progbits
