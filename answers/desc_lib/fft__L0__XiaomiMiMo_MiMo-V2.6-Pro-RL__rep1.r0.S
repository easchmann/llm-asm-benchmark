/*
 *  void fft(long n, const double *tw, const double *x, double *y);
 *
 *  x, y : n interleaved complex numbers  ->  2*n doubles
 *  tw   : n/2 interleaved complex numbers ->  n doubles (none for n == 1)
 *
 *  Radix-2 decimation-in-time Cooley-Tukey:
 *      1) bit-reversal copy            x -> y
 *      2) log2(n) butterfly stages
 *
 *  Every floating point operation is performed exactly as in the
 *  reference (separate multiplies, then subtract/add), so the output is
 *  bit-identical to the reference implementation.  Only AVX instructions
 *  (256-bit packed doubles) are used; no calls, no AVX-512.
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

        movq    %rdi, %r13          /* r13 = n          */
        movq    %rsi, %r14          /* r14 = tw         */
        movq    %rdx, %r12          /* r12 = x          */
        movq    %rcx, %r15          /* r15 = y          */

        /* -------------------------------------------------------- *
         *  bit-reversal permutation:  y[rev(i)] = x[i]              *
         *  r is updated by re-reversing a binary increment          *
         * -------------------------------------------------------- */
        movq    %r13, %r10
        shrq    $1, %r10            /* r10 = n/2                   */
        xorq    %rbp, %rbp          /* rbp = r = 0                 */
        xorq    %rax, %rax          /* rax = i = 0                 */
        movq    %r12, %rdx          /* rdx = &x[0]                 */

        .p2align 4
.Lrev:
        vmovupd (%rdx), %xmm0           /* x[2i], x[2i+1]        */
        movq    %rbp, %r9
        shlq    $4, %r9                 /* 16*r (bytes)          */
        vmovupd %xmm0, (%r15,%r9)       /* y[2r], y[2r+1]        */
        addq    $16, %rdx

        /* r  <-  bitrev(bitrev(r) + 1) */
        movq    %rbp, %r8
        movq    %r10, %r9               /* bit = n/2             */
.Lrevup:
        testq   %r8, %r9
        je      .Lrevupd
        xorq    %r9, %r8                /* clear that bit        */
        shrq    $1, %r9
        jmp     .Lrevup
.Lrevupd:
        orq     %r9, %r8                /* set the first 0 bit   */
        movq    %r8, %rbp

        addq    $1, %rax
        cmpq    %r13, %rax
        jl      .Lrev

        /* -------------------------------------------------------- *
         *  butterfly stages:  half = len/2, step = n/len            *
         *  invariant:  half * step == n/2                           *
         * -------------------------------------------------------- */
        cmpq    $2, %r13
        jl      .Lend

        movq    $1, %rbp            /* half = 1                 */
        movq    %r13, %r10
        shrq    $1, %r10            /* step = n/2               */

        .p2align 4
.Lstage:
        leaq    (%rbp,%rbp), %r11   /* len = 2*half             */
        movq    %r11, %r12
        shlq    $3, %r12            /* b_off = 8*len bytes      */
        movq    %r13, %rax
        shlq    $4, %rax
        leaq    (%r15,%rax), %r9    /* y_end = y + 16*n         */

        cmpq    $1, %rbp
        je      .Lhalf1

        /* --- half >= 2: 2 butterflies per 256-bit iteration --- */
        movq    %r10, %r11
        shlq    $4, %r11            /* r11 = 16*step (w stride) */
        movq    %r11, %rdx
        addq    %rdx, %rdx          /* rdx = 32*step (advance)  */
        movq    %r15, %rbx          /* block base pointer       */

        .p2align 4
.Lblock:
        leaq    (%rbx,%r12), %rsi   /* pB = y + 16*(s+half)     */
        movq    %rbx, %rdi          /* pA = y + 16*s            */
        movq    %r14, %rcx          /* pW0 = tw+16*j*step       */
        movq    %rbp, %rax
        shrq    $1, %rax            /* iterations = half/2      */

        .p2align 4
.Lvc:
        vmovupd     (%rdi), %ymm0       /* a = [ar0,ai0,ar1,ai1] */
        vmovupd     (%rsi), %ymm2       /* b = [br0,bi0,br1,bi1] */
        vmovupd     (%rcx), %xmm3       /* w for j               */
        vmovupd     (%rcx,%r11), %xmm4  /* w for j+1             */
        vinsertf128 $1, %xmm4, %ymm3, %ymm3
        vpermilpd   $15, %ymm2, %ymm4  /* [bi0,br0,bi1,br1]     */
        vmulpd      %ymm2, %ymm3, %ymm1
        vmulpd      %ymm4, %ymm3, %ymm5
        vhsubpd     %ymm1, %ymm1, %ymm6
        vhaddpd     %ymm5, %ymm5, %ymm7
        vunpcklpd   %ymm7, %ymm6, %ymm1 /* t = [tr0,ti0,tr1,ti1] */
        vsubpd      %ymm1, %ymm0, %ymm2 /* b' = a - t            */
        vaddpd      %ymm1, %ymm0, %ymm0 /* a' = a + t            */
        vmovupd     %ymm2, (%rsi)
        vmovupd     %ymm0, (%rdi)
        addq        $32, %rdi
        addq        $32, %rsi
        addq        %rdx, %rcx
        decq        %rax
        jnz         .Lvc

        leaq    (%rbx,%r12,2), %rbx /* advance 16*len bytes     */
        cmpq    %r9, %rbx
        jb      .Lblock
        jmp     .Lnext

        .p2align 4
.Lhalf1:
        /* half == 1: only j == 0, so the twiddle is tw[0] always */
        vmovupd (%r14), %xmm3
        movq    %r15, %rax
        movq    %r11, %rdx
        shlq    $4, %rdx            /* 16*len bytes              */

        .p2align 4
.Lloop1:
        vmovupd     (%rax), %xmm0
        vmovupd     (%rax,%r12), %xmm2
        vpermilpd   $3, %xmm2, %xmm4        /* [bi, br]          */
        vmulpd      %xmm2, %xmm3, %xmm1
        vmulpd      %xmm4, %xmm3, %xmm5
        vhsubpd     %xmm1, %xmm1, %xmm6
        vhaddpd     %xmm5, %xmm5, %xmm7
        vunpcklpd   %xmm7, %xmm6, %xmm1     /* [tr, ti]          */
        vsubpd      %xmm1, %xmm0, %xmm2
        vaddpd      %xmm1, %xmm0, %xmm0
        vmovupd     %xmm2, (%rax,%r12)
        vmovupd     %xmm0, (%rax)
        addq        %rdx, %rax
        cmpq        %r9, %rax
        jb          .Lloop1

        .p2align 4
.Lnext:
        cmpq        $1, %r10            /* step == 1  <=> len == n */
        je          .Lend
        shlq        $1, %rbp            /* half *= 2               */
        shrq        $1, %r10            /* step /= 2               */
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
