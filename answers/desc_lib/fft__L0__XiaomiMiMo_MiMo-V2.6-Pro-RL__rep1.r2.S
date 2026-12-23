/*
 *  void fft(long n, const double *tw, const double *x, double *y);
 *
 *  System V AMD64 ABI:  rdi = n, rsi = tw, rdx = x, rcx = y
 *
 *  x, y : n interleaved complex numbers  ==  2*n doubles
 *  tw   : n/2 interleaved complex numbers == n doubles (empty when n == 1)
 *
 *  Radix-2 decimation-in-time Cooley-Tukey FFT:
 *
 *      1) bit-reversal permutation:  y[rev(i)] = x[i]
 *      2) log2(n) butterfly stages:  len = 2, 4, ..., n
 *
 *  Butterfly, exactly as the reference (no reassociation):
 *      tr = wr*b[0] - wi*b[1];  ti = wr*b[1] + wi*b[0];
 *      b[0] = a[0] - tr;   b[1] = a[1] - ti;
 *      a[0] = a[0] + tr;   a[1] = a[1] + ti;
 *
 *  The vector kernel performs two butterflies (j, j+1) at a time and
 *  forms exactly the four products of the reference:
 *
 *      [br0,bi0,br1,bi1]  --mul w, hsub-->  [tr0,tr0,tr1,tr1]
 *      [bi0,br0,bi1,br1]  --mul w, hadd-->  [ti0,ti0,ti1,ti1]
 *      t = unlpd(tr, ti) = [tr0,ti0,tr1,ti1]
 *
 *  Only SSE2 / AVX / AVX2 instructions are used (no AVX-512, no calls);
 *  VZEROUPPER is executed before returning.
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

        movq    %rdi, %r13              /* n   */
        movq    %rsi, %r14              /* tw  */
        movq    %rdx, %r12              /* x   */
        movq    %rcx, %r15              /* y   */

        /* ---------------------------------------------------------- *
         *  bit-reversed copy:  y[rev(i)] = x[i]
         *  r is maintained in bit-reversed counter order:
         *   clear the leading (most significant) set bits going down,
         *   then set the first zero bit  ->  rev(i+1)
         * ---------------------------------------------------------- */
        movq    %r13, %r10
        shrq    $1, %r10                /* mask = n/2  (top bit)        */
        xorq    %rbp, %rbp              /* r = 0                        */
        xorq    %rax, %rax              /* i = 0                        */
        movq    %r12, %rdx              /* px = x                       */

        .p2align 4
.Lrev:
        vmovupd (%rdx), %xmm0           /* x[2i], x[2i+1]               */
        movq    %rbp, %r9
        shlq    $4, %r9                 /* 16*r bytes                   */
        vmovupd %xmm0, (%r15,%r9)       /* y[2r], y[2r+1]               */
        addq    $16, %rdx

        movq    %rbp, %r8
        movq    %r10, %r9
.Lrevup:
        testq   %r8, %r9
        je      .Lrevupd
        xorq    %r9, %r8                /* clear that bit               */
        shrq    $1, %r9
        jmp     .Lrevup
.Lrevupd:
        orq     %r9, %r8                /* set the first zero bit       */
        movq    %r8, %rbp

        addq    $1, %rax
        cmpq    %r13, %rax
        jb      .Lrev

        /* ---------------------------------------------------------- *
         *  butterfly stages
         *  half = len/2 (rbp),  step = n/len (r10)
         *  invariant:  half * step == n/2
         * ---------------------------------------------------------- */
        movq    %r13, %r9
        shlq    $4, %r9
        leaq    (%r15,%r9), %rsi        /* rsi = y + 16*n  (end)        */

        cmpq    $2, %r13
        jb      .Lend

        movq    $1, %rbp                /* half = len/2 = 1             */
        movq    %r13, %r10
        shrq    $1, %r10                /* step = n/len = n/2           */

        .p2align 4
.Lstage:
        cmpq    $1, %rbp
        je      .Lhalf1

        /* ------- half >= 2 : 2 butterflies per 256-bit iteration ----- */
        movq    %rbp, %r8
        shlq    $4, %r8                 /* 16*half  (a -> b distance)   */
        movq    %r10, %r9
        shlq    $4, %r9                 /* 16*step  (w(j+1) - w(j))     */
        leaq    (%r9,%r9), %rbx         /* 32*step  (w step per iter.)  */
        movq    %r15, %r11              /* block base pointer           */

        .p2align 4
.Lblock:
        movq    %r11, %rdi              /* pA = y + 16*s                */
        leaq    (%r11,%r8), %rdx        /* pB = y + 16*(s+half)         */
        movq    %r14, %rcx              /* pW = tw + 16*j*step          */
        movq    %rbp, %rax
        shrq    $1, %rax                /* half/2 iterations            */

        .p2align 4
.Lvec:
        vmovupd     (%rdi), %ymm0           /* a = [ar0,ai0,ar1,ai1]    */
        vmovupd     (%rdx), %ymm2           /* b = [br0,bi0,br1,bi1]    */
        vmovupd     (%rcx), %xmm3           /* w for j                  */
        vmovupd     (%rcx,%r9), %xmm4       /* w for j+1                */
        vinsertf128 $1, %xmm4, %ymm3, %ymm3 /* w = [wr0,wi0,wr1,wi1]   */
        vshufpd     $5, %ymm2, %ymm2, %ymm4 /* b swapped in each lane  */
        vmulpd      %ymm3, %ymm2, %ymm1     /* [wr*br, wi*bi, ...]      */
        vmulpd      %ymm3, %ymm4, %ymm5     /* [wr*bi, wi*br, ...]      */
        vhsubpd     %ymm1, %ymm1, %ymm6     /* [tr0,tr0,tr1,tr1]        */
        vhaddpd     %ymm5, %ymm5, %ymm7     /* [ti0,ti0,ti1,ti1]        */
        vunpcklpd   %ymm7, %ymm6, %ymm1     /* t = [tr0,ti0,tr1,ti1]    */
        vsubpd      %ymm1, %ymm0, %ymm2     /* b' = a - t               */
        vaddpd      %ymm1, %ymm0, %ymm0     /* a' = a + t               */
        vmovupd     %ymm2, (%rdx)
        vmovupd     %ymm0, (%rdi)

        addq        $32, %rdi
        addq        $32, %rdx
        addq        %rbx, %rcx
        decq        %rax
        jnz         .Lvec

        leaq        (%r11,%r8,2), %r11      /* pBlock += 16*len bytes   */
        cmpq        %rsi, %r11
        jb          .Lblock
        jmp         .Lnext

        /* ------- half == 1 : only j == 0, twiddle is tw[0] ---------- */
        .p2align 4
.Lhalf1:
        vmovupd     (%r14), %xmm5           /* w = tw[0] = [wr,wi]      */
        movq        %rbp, %r8
        shlq        $4, %r8
        addq        %r8, %r8                /* 32*half = 16*len bytes   */
        movq        %r15, %rdi

        .p2align 4
.Lh1:
        vmovupd     (%rdi), %xmm0           /* a = [ar,ai]              */
        vmovupd     16(%rdi), %xmm2         /* b = [br,bi]              */
        vshufpd     $1, %xmm2, %xmm2, %xmm4 /* [bi,br]                 */
        vmulpd      %xmm5, %xmm2, %xmm1     /* [wr*br, wi*bi]           */
        vmulpd      %xmm5, %xmm4, %xmm3     /* [wr*bi, wi*br]           */
        vhsubpd     %xmm1, %xmm1, %xmm6     /* [tr, tr]                 */
        vhaddpd     %xmm3, %xmm3, %xmm7     /* [ti, ti]                 */
        vunpcklpd   %xmm7, %xmm6, %xmm1     /* [tr, ti]                 */
        vsubpd      %xmm1, %xmm0, %xmm2     /* b' = a - t               */
        vaddpd      %xmm1, %xmm0, %xmm0     /* a' = a + t               */
        vmovupd     %xmm2, 16(%rdi)
        vmovupd     %xmm0, (%rdi)

        addq        %r8, %rdi
        cmpq        %rsi, %rdi
        jb          .Lh1

        .p2align 4
.Lnext:
        cmpq        $1, %r10                /* step == 1 <=> len == n   */
        je          .Lend
        shlq        $1, %rbp                /* half *= 2                */
        shrq        $1, %r10                /* step /= 2                */
        jmp         .Lstage

        .p2align 4
.Lend:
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
