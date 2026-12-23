/* call-id: 704916
 * void fft(long n, const double *tw, const double *x, double *y)
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 * Iterative radix-2 Cooley-Tukey, decimation in time.
 */
        .text
        .globl  fft
        .type   fft, @function
fft:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

/* ---------------- bit-reversal permutation copy: y[rev(i)] = x[i] -------- */
        xorq    %r10, %r10              /* byte offset into x (16*i)        */
        xorq    %r9,  %r9               /* j = bit-reversal of i            */
        movq    %rdi, %rax
        shlq    $4,   %rax              /* total bytes = 16*n               */
.Lrev:
        vmovupd (%rdx,%r10), %xmm0      /* one complex number              */
        movq    %r9,  %r11
        shlq    $4,   %r11              /* 16*j                            */
        vmovupd %xmm0, (%rcx,%r11)

        movq    %rdi, %r11
        shrq    $1,   %r11              /* bit = n/2                       */
.Lrevinc:
        testq   %r11, %r9
        jz      .Lrevdone
        xorq    %r11, %r9
        shrq    $1,   %r11
        jmp     .Lrevinc
.Lrevdone:
        orq     %r11, %r9

        addq    $16,  %r10
        cmpq    %rax, %r10
        jb      .Lrev

        cmpq    $2,   %rdi
        jb      .Ldone                  /* n == 1: copy only               */

/* ---------------- stage h = 1 (all twiddles equal 1) -------------------- */
        xorq    %r10, %r10
        movq    %rdi, %rax
        shlq    $4,   %rax              /* 16*n bytes, multiple of 32      */
.Lh1:
        vmovupd (%rcx,%r10), %ymm0      /* [ar0,ai0, br0,bi0]              */
        vperm2f128 $0x01, %ymm0, %ymm0, %ymm1   /* [br,bi, ar,ai]          */
        vaddpd  %ymm1, %ymm0, %ymm2     /* low  lane = a+b                 */
        vsubpd  %ymm0, %ymm1, %ymm3     /* high lane = a-b                 */
        vblendpd $0x0C, %ymm3, %ymm2, %ymm0
        vmovupd %ymm0, (%rcx,%r10)
        addq    $32,  %r10
        cmpq    %rax, %r10
        jb      .Lh1

/* ---------------- stages h = 2,4,...,n/2 -------------------------------- */
        movq    $2,   %r8               /* h                               */
        movq    %rdi, %r9
        shlq    $2,   %r9               /* twiddle stride bytes = 4*n      */
                                        /*  = 16 * n/(2h) for h = 2        */
        movq    %rdi, %r13
        shlq    $4,   %r13              /* 16*n                            */

.Lstage:
        cmpq    %rdi, %r8
        jae     .Ldone

        movq    %r8,  %r12
        shlq    $4,   %r12              /* half-block bytes = 16*h         */
        movq    %r8,  %rbx
        shlq    $5,   %rbx              /* block bytes      = 32*h         */
        xorq    %r10, %r10              /* block offset                    */

.Lblock:
        movq    %rsi, %r15              /* twiddle pointer                 */
        leaq    (%rcx,%r10), %rbp       /* &y[block]                       */
        xorq    %r14, %r14              /* bytes done inside half block    */

.Lbfly:
        vmovupd (%r15), %xmm2                   /* w0                      */
        vinsertf128 $1, (%r15,%r9), %ymm2, %ymm2 /* [w0, w1]               */

        vmovupd (%rbp),       %ymm0     /* a (2 complex)                   */
        vmovupd (%rbp,%r12),  %ymm1     /* b (2 complex)                   */

        vmovddup %ymm2, %ymm3           /* [wr0,wr0, wr1,wr1]              */
        vshufpd  $0x0F, %ymm2, %ymm2, %ymm4   /* [wi0,wi0, wi1,wi1]        */
        vshufpd  $0x05, %ymm1, %ymm1, %ymm5   /* [bi0,br0, bi1,br1]        */

        vmulpd   %ymm3, %ymm1, %ymm6    /* wr*b                            */
        vmulpd   %ymm4, %ymm5, %ymm7    /* wi*swap(b)                      */
        vaddsubpd %ymm7, %ymm6, %ymm1   /* t = w*b                         */

        vaddpd   %ymm1, %ymm0, %ymm6
        vsubpd   %ymm1, %ymm0, %ymm7
        vmovupd  %ymm6, (%rbp)
        vmovupd  %ymm7, (%rbp,%r12)

        addq    $32,  %rbp
        leaq    (%r15,%r9,2), %r15      /* advance twiddle by 2*step       */
        addq    $32,  %r14
        cmpq    %r12, %r14
        jb      .Lbfly

        addq    %rbx, %r10
        cmpq    %r13, %r10
        jb      .Lblock

        shlq    $1,   %r8               /* h   *= 2                        */
        shrq    $1,   %r9               /* step/= 2                        */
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
