/*
 * void fft(long n, const double *tw, const double *x, double *y);
 *
 * Radix-2 decimation-in-time complex FFT ("butterfly from the bottom up").
 *   y_k = sum_j x_j * omega^(j k),  omega = exp(-2*pi*i/n)
 *
 *   x, y : n complex numbers, interleaved: (re0, im0, re1, im1, ...)
 *   tw   : n/2 complex numbers, tw_m = omega^m, m = 0 .. n/2-1
 *
 * Algorithm
 *   1) bit-reversed copy of x into y
 *   2) Cooley-Tukey passes in y, one per bit of n:
 *        for every block of 2m complex values
 *            t      = y[j+m] * tw[j*p]
 *            y[j]   = y[j]   + t
 *            y[j+m] = y[j]   - t
 *        with p = n/(2m)  (index step in tw) and j = 0 .. m-1
 *      (tw index j*p is always < n/2, so the twiddle table is sufficient)
 *
 * Uses SSE2/AVX (no AVX-512), makes no calls.
 */

        .text
        .globl  fft
        .type   fft, @function
fft:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rcx, %rbx              /* rbx = y                       */
        movq    %rdi, %r12              /* r12 = n                       */

        cmpq    $1, %r12
        je      .Lcopy1                 /* n == 1: plain copy            */

        /*
         * ---------------- bit reversed copy  x -> y ----------------
         * Elements are processed in pairs (x[2k],x[2k+1]) -> (y[s],y[s+n/2])
         * with s = rev{k} in n/2 bits;  r14 holds 16*s (a byte offset),
         * so all the counter updates can be done in the scaled domain.
         * r13 = y + 8n = &y[n/2] (start of the second store address).
         * r15 = 16*(n/2 >> 1) = the "bit" used by the reversed counter.
         */
        leaq    (%rbx,%r12,8), %r13     /* r13 = y + 8*n bytes           */
        xorl    %r14d, %r14d            /* r14 = 16 * rev counter        */
        movq    %r12, %r15
        shrq    $2, %r15
        shlq    $4, %r15                /* r15 = 16 * (n/4)              */
        movq    %r12, %rdi
        shrq    $1, %rdi                /* number of pairs = n/2         */

        .p2align 4
.Lrev:
        vmovupd (%rdx), %ymm0           /* x[2k], x[2k+1]                */
        vmovupd %xmm0, (%rbx,%r14)      /* y[s]            (low 128)     */
        vextractf128 $1, %ymm0, %xmm1
        vmovupd %xmm1, (%r13,%r14)      /* y[s + n/2]      (high 128)    */
        addq    $32, %rdx

        /* advance the bit reversed counter of n/2 bits */
        movq    %r15, %r11
.Lrevadv:
        testq   %r14, %r11
        jz      .Lrevadvdone
        xorq    %r11, %r14
        shrq    $1, %r11
        jmp     .Lrevadv
.Lrevadvdone:
        xorq    %r11, %r14
        decq    %rdi
        jnz     .Lrev

        /* ------------- first pass (m = 1): no twiddles ------------- */
        /* each block is one pair (a,b) -> (a+b, a-b)                    */
        movq    %r12, %rax
        shrq    $1, %rax                /* n/2 blocks                    */
        movq    %rbx, %rcx
        .p2align 4
.Lstage1:
        vmovupd (%rcx), %ymm0           /* [a0 a1 b0 b1]                 */
        vperm2f128 $0x01, %ymm0, %ymm0, %ymm1   /* [b ... a ...]         */
        vaddpd  %ymm1, %ymm0, %ymm2
        vsubpd  %ymm1, %ymm0, %ymm3
        vperm2f128 $0x20, %ymm3, %ymm2, %ymm0   /* [a+b, a-b]            */
        vmovupd %ymm0, (%rcx)
        addq    $32, %rcx
        decq    %rax
        jnz     .Lstage1

        cmpq    $4, %r12
        jb      .Lreturn                /* n = 1,2: work finished        */

        /* ----------------- remaining passes, m >= 2 ---------------- */
        /*
         *   r14 = m   (half block, complex numbers)
         *   r15 = p = n/(2m)  (twiddle index step, also # of blocks)
         *   rdx = 16*m  (byte distance a-half <-> b-half)
         *   rax = 16*p  (byte step of the twiddle pointer per complex)
         *   r8, r9 = running pointers in the a-/b-half
         *   r10    = running twiddle pointer (starts at tw[0] per block)
         *   r11    = m/2 iterations,  rcx = block counter
         *
         * Complex multiply of 2 complex numbers packed in one ymm:
         *   permilpd 0x00 : [ar ar br br]      (reals duplicated)
         *   permilpd 0x0f : [ai ai bi bi]      (imag duplicated)
         *   permilpd 0x05 : [ti tr ti tr]      (w swapped per 128 lane)
         *   addsub of (ar * w) and (ai * wsw)  ->  (a+bi)*(w)
         */
        movq    $2, %r14                /* m = 2                         */
        movq    %r12, %r15
        shrq    $2, %r15                /* p = n/(2m)                    */
        .p2align 4
.Lstage:
        movq    %r14, %rdx
        shlq    $4, %rdx                /* rdx = 16*m                    */
        movq    %r15, %rax
        shlq    $4, %rax                /* rax = 16*p                    */
        movq    %rbx, %r8               /* block base                    */
        movq    %r15, %rcx              /* # blocks = p                  */
        .p2align 4
.Lblock:
        leaq    (%r8,%rdx), %r9         /* base of the b half            */
        movq    %rsi, %r10              /* twiddle pointer               */
        movq    %r14, %r11
        shrq    $1, %r11                /* m/2 iterations (2 complex)    */
        .p2align 4
.Linner:
        vmovupd (%r8), %ymm0            /* a : 2 complex                 */
        vmovupd (%r9), %ymm1            /* b : 2 complex                 */
        vmovupd (%r10), %xmm2           /* w[j]                          */
        vmovupd (%r10,%rax), %xmm3      /* w[j+1]                        */
        vinsertf128 $1, %xmm3, %ymm2, %ymm2   /* w = [w[j] w[j+1]]       */
        vpermilpd $0x00, %ymm1, %ymm3   /* b reals duplicated            */
        vpermilpd $0x0f, %ymm1, %ymm4   /* b imags duplicated            */
        vpermilpd $0x05, %ymm2, %ymm5   /* w swapped in both lanes       */
        vmulpd  %ymm2, %ymm3, %ymm3     /* b_re * w                      */
        vmulpd  %ymm5, %ymm4, %ymm4     /* b_im * wsw                    */
        vaddsubpd %ymm4, %ymm3, %ymm3   /* t = b * w                     */
        vaddpd  %ymm3, %ymm0, %ymm4     /* a + t                         */
        vsubpd  %ymm3, %ymm0, %ymm5     /* a - t                         */
        vmovupd %ymm4, (%r8)
        vmovupd %ymm5, (%r9)
        addq    $32, %r8
        addq    $32, %r9
        leaq    (%r10,%rax,2), %r10     /* tw += 32*p bytes              */
        decq    %r11
        jnz     .Linner

        addq    %rdx, %r8               /* next block base               */
        decq    %rcx
        jnz     .Lblock

        shlq    $1, %r14                /* m  *= 2                       */
        shrq    $1, %r15                /* p  /= 2                       */
        cmpq    %r12, %r14
        jb      .Lstage

.Lreturn:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

.Lcopy1:
        vmovupd (%rdx), %xmm0
        vmovupd %xmm0, (%rbx)
        jmp     .Lreturn

        .size   fft, .-fft
