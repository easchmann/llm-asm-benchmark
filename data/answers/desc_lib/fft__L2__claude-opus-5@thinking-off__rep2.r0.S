/* fft.S — x86-64 radix-2 iterative FFT (Cooley-Tukey, DIT)
 *
 * void fft(long n, const double *tw, const double *x, double *y)
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * y_k = sum_j x_j * omega^(j*k),  omega = e^(-2*pi*i/n)
 * tw[m] = omega^m for 0 <= m < n/2.
 *
 * Method: bit-reversal permuted copy x -> y, then in-place
 * decimation-in-time butterflies over log2(n) stages.
 * At half-size h the twiddle for index j is tw[j * (n/(2h))].
 *
 * Requires SSE2 + AVX. No AVX-512, no external calls.
 */

        .text
        .globl  fft
        .type   fft, @function

fft:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        cmp     $1, %rdi
        jne     .Lbigger

        /* n == 1: plain copy of one complex number */
        movupd  (%rdx), %xmm0
        movupd  %xmm0, (%rcx)
        jmp     .Ldone

.Lbigger:
/* ---------------------------------------------------------------------
 * Bit-reversal copy:  y[rev(j)] = x[j]
 *   r8  = 2*j            (index in doubles into x)
 *   r9  = 16*rev(j)      (byte offset into y)
 *   r10 = n*8            (byte-offset mask of the reversal's top bit)
 * Incremental reversed-counter increment:
 *   bit = r10; while (r9 & bit) { r9 ^= bit; bit >>= 1; } r9 |= bit;
 * --------------------------------------------------------------------- */
        mov     %rdi, %r10
        shl     $3, %r10                /* n*8 == 16*(n/2) */
        xor     %r8, %r8                /* 2*j = 0 */
        xor     %r9, %r9                /* rev byte offset = 0 */

        mov     %rdi, %rax
        add     %rax, %rax              /* rax = 2*n doubles = loop bound */

.Lbrev_loop:
        movupd  (%rdx,%r8,8), %xmm0     /* x[j] (real,imag) */
        movupd  %xmm0, (%rcx,%r9)       /* -> y[rev(j)] */

        add     $2, %r8
        mov     %r10, %r11              /* bit = top bit */
.Lbrev_carry:
        test    %r11, %r9
        jz      .Lbrev_set
        xor     %r11, %r9               /* clear it, carry into next */
        shr     $1, %r11
        jmp     .Lbrev_carry
.Lbrev_set:
        or      %r11, %r9

        cmp     %rax, %r8
        jb      .Lbrev_loop

/* ---------------------------------------------------------------------
 * Stage h = 1: twiddle is 1, pairs are adjacent complex numbers.
 *   y[i] = a + b ;  y[i+1] = a - b
 * --------------------------------------------------------------------- */
        mov     %rcx, %rax              /* running pointer */
        mov     %rdi, %r8
        shr     $1, %r8                 /* n/2 pairs */
.Lstage1:
        movupd  (%rax), %xmm0           /* a */
        movupd  16(%rax), %xmm1         /* b */
        movapd  %xmm0, %xmm2
        addpd   %xmm1, %xmm0            /* a + b */
        subpd   %xmm1, %xmm2            /* a - b */
        movupd  %xmm0, (%rax)
        movupd  %xmm2, 16(%rax)
        add     $32, %rax
        dec     %r8
        jnz     .Lstage1

        cmp     $2, %rdi
        je      .Ldone

/* ---------------------------------------------------------------------
 * Stages h = 2, 4, ..., n/2.  Two j per iteration using 256-bit ops.
 *   r12 = h                     (complex half-block size, even)
 *   r13 = n/(2h)                (tw stride in complex units
 *                                AND the number of blocks)
 *   r15 = 16*h                  (byte distance from a to b)
 *   rbp = 32*r13                (tw byte advance for two j)
 * --------------------------------------------------------------------- */
        mov     $2, %r12                /* h = 2 */

.Lstage_loop:
        mov     %rdi, %rax
        shr     $1, %rax                /* n/2 */
        xor     %rdx, %rdx
        div     %r12                    /* rax = (n/2)/h */
        mov     %rax, %r13              /* stride == block count */

        mov     %r12, %r15
        shl     $4, %r15                /* 16*h */

        mov     %r13, %rbp
        shl     $5, %rbp                /* 32*stride */

        mov     %r13, %rax
        shl     $4, %rax
        mov     %rax, %r14              /* 16*stride: tw gap between j, j+1 */

        mov     %rcx, %rbx              /* block base = y */
        mov     %r13, %rdx              /* remaining blocks */

.Lblock_loop:
        mov     %rbx, %r8               /* pa */
        lea     (%rbx,%r15), %r9        /* pb = pa + 16*h */
        mov     %rsi, %r10              /* pw = tw */
        mov     %r12, %r11              /* j remaining = h */

.Ljloop:
        /* gather two consecutive twiddles into one ymm */
        vmovupd         (%r10), %xmm2           /* [wr0,wi0] */
        vmovupd         (%r10,%r14), %xmm3      /* [wr1,wi1] */
        vinsertf128     $1, %xmm3, %ymm2, %ymm2 /* [wr0,wi0,wr1,wi1] */

        vmovupd         (%r8), %ymm0            /* a (two complex) */
        vmovupd         (%r9), %ymm1            /* b (two complex) */

        /* t = w*b :  tr = wr*br - wi*bi ,  ti = wr*bi + wi*br */
        vmovddup        %ymm2, %ymm4            /* [wr,wr] per lane */
        vunpckhpd       %ymm2, %ymm2, %ymm5     /* [wi,wi] per lane */
        vmulpd          %ymm1, %ymm4, %ymm4     /* [wr*br, wr*bi] */
        vshufpd         $0x5, %ymm1, %ymm1, %ymm6 /* [bi, br] per lane */
        vmulpd          %ymm6, %ymm5, %ymm5     /* [wi*bi, wi*br] */
        vaddsubpd       %ymm5, %ymm4, %ymm4     /* [tr, ti] */

        vaddpd          %ymm4, %ymm0, %ymm7     /* a + t */
        vsubpd          %ymm4, %ymm0, %ymm3     /* a - t */
        vmovupd         %ymm7, (%r8)
        vmovupd         %ymm3, (%r9)

        add     $32, %r8
        add     $32, %r9
        add     %rbp, %r10
        sub     $2, %r11
        jnz     .Ljloop

        /* advance to next block: 2*h complex = 32*h bytes */
        lea     (%r15,%r15), %rax
        add     %rax, %rbx
        dec     %rdx
        jnz     .Lblock_loop

        add     %r12, %r12              /* h *= 2 */
        mov     %rdi, %rax
        shr     $1, %rax
        cmp     %rax, %r12
        jbe     .Lstage_loop

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   fft, .-fft
        .section        .note.GNU-stack,"",@progbits
