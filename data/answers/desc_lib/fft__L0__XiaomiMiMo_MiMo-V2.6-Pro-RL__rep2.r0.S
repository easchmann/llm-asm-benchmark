/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * x, y : n complex numbers, interleaved (2*n doubles)
 * tw   : n/2 complex numbers, interleaved
 *
 * System V AMD64: n = %rdi, tw = %rsi, x = %rdx, y = %rcx
 *
 * Strategy (same arithmetic as the reference, only vectorised):
 *   1) out-of-place bit-reversal copy x -> y
 *   2) len = 2 stage: twiddle is tw[0] for every butterfly
 *   3) len = 4 .. n stages: two butterflies per iteration on 4 doubles
 *
 *   a pair of complex numbers (2*16 bytes) fits a ymm register:
 *   A = [a0r, a0i, a1r, a1i],  B = [b0r, b0i, b1r, b1i], W = [w0r, w0i, w1r, w1i]
 *
 *   t = w * b  (complex) is computed as
 *       u = Wre * B,  v = Wim * swap(B),  t = addsub(u, v)
 *   then  a  <- A + t,   b  <- A - t
 *
 * Only SSE/AVX (no AVX-512) is used; no function is called.
 */

        .text
        .p2align 4, 0x90

        .globl  fft
        .type   fft, @function
fft:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* rbx = n                 */
        movq    %rsi, %r12              /* r12 = tw                */
        movq    %rcx, %r13              /* r13 = y (base)          */
        movq    %rdx, %r15              /* r15 = x (walking)       */

        /* ------------------------------------------------------- */
        /*  bit reversal:  y[bitrev(i)] = x[i]                      */
        /*  r is kept as a bit-reversed counter                     */
        /* ------------------------------------------------------- */
        movq    %rbx, %r8
        shrq    $1, %r8                 /* r8 = n >> 1 (constant)  */
        xorl    %r14d, %r14d            /* i = 0                   */
        xorl    %eax, %eax              /* r = 0                   */

.Lbitrev:
        cmpq    %rbx, %r14
        jge     .Lbitrev_end

        leaq    (%rax,%rax), %rcx       /* 2 * r                   */
        vmovupd (%r15), %xmm0           /* x[2i], x[2i+1]          */
        vmovupd %xmm0, (%r13,%rcx,8)    /* y[2r], y[2r+1]          */
        addq    $32, %r15

        /* r <- bitrev(i + 1) */
        movq    %r8, %rsi               /* mask = n >> 1           */
.Lbinc:
        testq   %rsi, %rsi
        jz      .Lbinc_end
        testq   %rax, %rsi
        jz      .Lbinc_end
        xorq    %rsi, %rax
        shrq    $1, %rsi
        jmp     .Lbinc
.Lbinc_end:
        orq     %rsi, %rax

        incq    %r14
        jmp     .Lbitrev
.Lbitrev_end:

        cmpq    $2, %rbx
        jl      .Lreturn                /* n == 1: everything done */

        /* ------------------------------------------------------- */
        /*  stage len = 2 : every butterfly uses w = tw[0]          */
        /* ------------------------------------------------------- */
        vmovupd (%r12), %xmm7                   /* [wr, wi]        */
        vinsertf128 $1, %xmm7, %ymm7, %ymm7     /* [wr,wi,wr,wi]   */
        vshufpd $0x00, %ymm7, %ymm7, %ymm8      /* Wre             */
        vshufpd $0x0f, %ymm7, %ymm7, %ymm9      /* Wim             */

        movq    %rbx, %rcx
        shrq    $2, %rcx                /* n/4 iterations          */
        movq    %r13, %rdi              /* 4 complexes per loop    */
        testq   %rcx, %rcx
        jz      .Lst1_tail

.Lst1:
        vmovupd (%rdi), %ymm0           /* [a0, b0]                */
        vmovupd 32(%rdi), %ymm1         /* [a1, b1]                */
        vperm2f128 $0x00, %ymm1, %ymm0, %ymm2   /* A = [a0, a1]   */
        vperm2f128 $0x11, %ymm1, %ymm0, %ymm3   /* B = [b0, b1]   */
        vshufpd $0x05, %ymm3, %ymm3, %ymm4      /* swap(B)        */
        vmulpd  %ymm8, %ymm3, %ymm5             /* u = Wre * B    */
        vmulpd  %ymm9, %ymm4, %ymm6             /* v = Wim * swap */
        vaddsubpd %ymm6, %ymm5, %ymm5           /* t              */
        vaddpd  %ymm5, %ymm2, %ymm0             /* A + t          */
        vsubpd  %ymm5, %ymm2, %ymm1             /* A - t          */
        vperm2f128 $0x00, %ymm1, %ymm0, %ymm2   /* [a0+t, b0-t]   */
        vperm2f128 $0x11, %ymm1, %ymm0, %ymm3   /* [a1+t, b1-t]   */
        vmovupd %ymm2, (%rdi)
        vmovupd %ymm3, 32(%rdi)
        addq    $64, %rdi
        decq    %rcx
        jnz     .Lst1

.Lst1_tail:
        /* n == 2 leaves exactly one butterfly unprocessed */
        cmpq    $2, %rbx
        jne     .Lstages

        vmovupd (%r13), %xmm0           /* a = [ar, ai]            */
        vmovupd 16(%r13), %xmm1         /* b = [br, bi]            */
        vshufpd $0x02, %xmm1, %xmm1, %xmm2      /* [bi, br]        */
        vshufpd $0x00, %xmm7, %xmm7, %xmm3      /* [wr, wr]        */
        vshufpd $0x03, %xmm7, %xmm7, %xmm4      /* [wi, wi]        */
        vmulpd  %xmm3, %xmm1, %xmm5             /* u               */
        vmulpd  %xmm4, %xmm2, %xmm6             /* v               */
        vaddsubpd %xmm6, %xmm5, %xmm1           /* t               */
        vaddpd  %xmm1, %xmm0, %xmm2             /* a + t           */
        vsubpd  %xmm1, %xmm0, %xmm3             /* a - t           */
        vmovupd %xmm2, (%r13)
        vmovupd %xmm3, 16(%r13)

        /* ------------------------------------------------------- */
        /*  remaining stages, len = 4 .. n                          */
        /* ------------------------------------------------------- */
.Lstages:
        movq    $4, %rbp                /* len = 4                 */

.Llen:
        cmpq    %rbx, %rbp
        jg      .Lreturn

        movq    %rbp, %rcx
        movq    %rbx, %r8
        shrq    %cl, %r8                /* step = n / len          */
        movq    %rbp, %rax
        shrq    $1, %rax                /* half = len / 2          */
        movq    %rax, %r9
        shrq    $1, %r9                 /* half/2 butterflies/round */
        movq    %r8, %r10
        shlq    $4, %r10                /* gap  = 16 * step        */
        leaq    (%r10,%r10), %r11       /* winc = 32 * step        */

        xorl    %r15d, %r15d            /* s = 0                   */

.Ls:
        cmpq    %rbx, %r15
        jge     .Ls_end

        leaq    (%r15,%r15), %rdx
        leaq    (%r13,%rdx,8), %rdi     /* a = y + 16*s            */
        leaq    (%rdi,%rbp,8), %rsi     /* b = a + 8*len           */
        movq    %r12, %rcx              /* w = tw                  */
        movq    %r9, %r14

.Lj:
        vmovupd (%rdi), %ymm0           /* A = [a0, a1]            */
        vmovupd (%rsi), %ymm1           /* B = [b0, b1]            */
        vmovupd (%rcx), %xmm2           /* w for j                 */
        vmovupd (%rcx,%r10), %xmm3      /* w for j + 1             */
        vinsertf128 $1, %xmm3, %ymm2, %ymm2     /* W               */
        vshufpd $0x00, %ymm2, %ymm2, %ymm3      /* Wre             */
        vshufpd $0x0f, %ymm2, %ymm2, %ymm4      /* Wim             */
        vshufpd $0x05, %ymm1, %ymm1, %ymm5      /* swap(B)         */
        vmulpd  %ymm3, %ymm1, %ymm6             /* u = Wre * B     */
        vmulpd  %ymm4, %ymm5, %ymm7             /* v = Wim * swap  */
        vaddsubpd %ymm7, %ymm6, %ymm6           /* t               */
        vaddpd  %ymm6, %ymm0, %ymm3             /* A + t           */
        vsubpd  %ymm6, %ymm0, %ymm4             /* A - t           */
        vmovupd %ymm3, (%rdi)
        vmovupd %ymm4, (%rsi)

        addq    $32, %rdi               /* next two a's            */
        addq    $32, %rsi               /* next two b's            */
        addq    %r11, %rcx              /* next two w's            */
        decq    %r14
        jnz     .Lj

        addq    %rbp, %r15              /* s += len                */
        jmp     .Ls

.Ls_end:
        addq    %rbp, %rbp              /* len *= 2                */
        jmp     .Llen

.Lreturn:
        vzerupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   fft, .-fft

        .section .note.GNU-stack,"",@progbits
