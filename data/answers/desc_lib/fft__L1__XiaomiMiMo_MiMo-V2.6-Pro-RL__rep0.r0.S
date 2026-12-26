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

        /* rdi = n, rsi = tw, rdx = x, rcx = y */
        movq    %rdi, %r14              /* r14 = n                    */
        movq    %rcx, %r15              /* r15 = y (output array)     */

        /* n == 1: y[0] = x[0] * w(0), w(0) = 1 */
        cmpq    $1, %r14
        jne     .Lcopy
        movsd   (%rdx), %xmm0
        movsd   8(%rdx), %xmm1
        movsd   %xmm0, (%rcx)
        movsd   %xmm1, 8(%rcx)
        jmp     .Lepilogue

        /* ---- copy x (2n doubles) into y, 4 doubles per step ---- */
.Lcopy:
        movq    %r14, %rdi
        addq    %rdi, %rdi              /* rdi = 2n doubles           */
        leaq    (%rdx,%rdi,8), %rax     /* one past the end of x      */
.Lcopyloop:
        vmovupd (%rdx), %ymm0
        vmovupd %ymm0, (%rcx)
        addq    $32, %rdx
        addq    $32, %rcx
        cmpq    %rax, %rdx
        jb      .Lcopyloop

        /* ---- in-place bit reversal of the n complex values in y ---- */
        xorl    %r9d, %r9d              /* j = 0                      */
        movq    $1, %rax                /* i = 1                      */
.Lbitrev:
        movq    %r14, %r8
        shrq    $1, %r8                 /* m = n/2                    */
.Lbitrevinner:
        cmpq    %r8, %r9
        jb      .Lbitrevinnerdone       /* while (j >= m)             */
        subq    %r8, %r9
        shrq    $1, %r8
        jmp     .Lbitrevinner
.Lbitrevinnerdone:
        addq    %r8, %r9                /* j += m                     */
        cmpq    %r9, %rax
        jae     .Lbitrevnext            /* swap only when i < j       */
        movq    %rax, %r10
        shlq    $4, %r10                /* 16*i                       */
        movq    %r9, %r11
        shlq    $4, %r11                /* 16*j                       */
        vmovupd (%r15,%r10), %xmm0
        vmovupd (%r15,%r11), %xmm1
        vmovupd %xmm1, (%r15,%r10)
        vmovupd %xmm0, (%r15,%r11)
.Lbitrevnext:
        incq    %rax
        cmpq    %r14, %rax
        jb      .Lbitrev

        /* ------------------------------------------------------------
           Radix-2 decimation-in-time stages on y.

           rbx = len (2, 4, ..., n)
           r12 = half = len/2
           rax = s    = n/len   (twiddle index step)
           r13 = 16*s (byte offset between consecutive twiddles)
           r10 = 32*s (byte offset for two butterflies)

           butterfly at data index u and v = u + half with the twiddle
           w(g*s) = tw[g*s]; since 0 <= g < half we always have
           g*s < n/2, so the table entry is used with the "+" rule.
        ------------------------------------------------------------ */
        movq    %r14, %rax
        shrq    $1, %rax                /* rax = n/2 (s for len = 2)  */
        movq    $2, %rbx                /* len = 2                    */

.Lstage:
        movq    %rbx, %r12
        shrq    $1, %r12                /* half = len/2               */
        movq    %rax, %r13
        shlq    $4, %r13                /* r13 = 16*s                 */
        leaq    (%r13,%r13), %r10       /* r10 = 32*s                 */

        xorq    %rdx, %rdx              /* base = 0                   */
.Lblock:
        movq    %rdx, %rdi
        shlq    $4, %rdi
        addq    %r15, %rdi              /* u = &y[base]               */
        movq    %r12, %r8
        shlq    $4, %r8
        addq    %rdi, %r8               /* v = &y[base + half]        */
        movq    %rsi, %r9               /* twiddle pointer at g = 0   */
        movq    %r12, %r11              /* count = half               */

        cmpq    $2, %r11
        jb      .Ltail                  /* half == 1 (len == 2)       */

        /* two butterflies per iteration (AVX) */
.Lvec:
        vmovupd (%rdi), %ymm0               /* a0, a1                 */
        vmovupd (%r8), %ymm1                /* b0, b1                 */
        vmovupd (%r9), %xmm2                /* w0 = [c0, d0]          */
        vmovupd (%r9,%r13,1), %xmm3         /* w1 = [c1, d1]          */
        vinsertf128 $1, %xmm3, %ymm2, %ymm2 /* [c0,d0,c1,d1]          */
        vpermilpd  $0x00, %ymm2, %ymm3      /* [c0,c0,c1,c1]          */
        vpermilpd  $0x0f, %ymm2, %ymm4      /* [d0,d0,d1,d1]          */
        vpermilpd  $0x11, %ymm1, %ymm5      /* [i0,r0,i1,r1]          */
        vmulpd     %ymm3, %ymm1, %ymm1      /* [br*c, i*c]            */
        vmulpd     %ymm4, %ymm5, %ymm5      /* [i*d, br*d]            */
        vaddsubpd  %ymm5, %ymm1, %ymm1      /* t = w * b              */
        vaddpd     %ymm1, %ymm0, %ymm6      /* a + t                  */
        vsubpd     %ymm1, %ymm0, %ymm7      /* a - t                  */
        vmovupd    %ymm6, (%rdi)
        vmovupd    %ymm7, (%r8)
        addq    $32, %rdi
        addq    $32, %r8
        addq    %r10, %r9                   /* next two twiddles      */
        subq    $2, %r11
        cmpq    $2, %r11
        jae     .Lvec

        /* one remaining butterfly (only when half is odd, i.e. == 1) */
.Ltail:
        cmpq    $1, %r11
        jne     .Lblockdone
        vmovupd (%rdi), %xmm0
        vmovupd (%r8), %xmm1
        vmovupd (%r9), %xmm2
        vpermilpd  $0x00, %xmm2, %xmm3      /* [c,c]                  */
        vpermilpd  $0x03, %xmm2, %xmm4      /* [d,d]                  */
        vpermilpd  $0x01, %xmm1, %xmm5      /* [i,r]                  */
        vmulpd     %xmm3, %xmm1, %xmm1      /* [br*c, i*c]            */
        vmulpd     %xmm4, %xmm5, %xmm5      /* [i*d, br*d]            */
        vaddsubpd  %xmm5, %xmm1, %xmm1      /* t = w * b              */
        vaddpd     %xmm1, %xmm0, %xmm6      /* a + t                  */
        vsubpd     %xmm1, %xmm0, %xmm7      /* a - t                  */
        vmovupd    %xmm6, (%rdi)
        vmovupd    %xmm7, (%r8)

.Lblockdone:
        addq    %rbx, %rdx              /* base += len                */
        cmpq    %r14, %rdx
        jb      .Lblock

        shlq    $1, %rbx                /* len *= 2                   */
        shrq    $1, %rax                /* s  /= 2                    */
        cmpq    %r14, %rbx
        jbe     .Lstage

.Lepilogue:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   fft, .-fft
