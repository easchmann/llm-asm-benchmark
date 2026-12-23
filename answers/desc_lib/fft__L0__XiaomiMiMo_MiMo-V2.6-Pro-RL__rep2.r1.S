/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * x, y : n complex numbers, interleaved doubles (2*n doubles each)
 * tw   : n/2 complex numbers (n doubles)
 *
 * System V AMD64:  rdi = n,  rsi = tw,  rdx = x,  rcx = y
 *
 *   1) out-of-place bit-reversal copy  x -> y
 *   2) stage len = 2 (every butterfly uses tw[0])
 *   3) stages len = 4 .. n , two butterflies per iteration,
 *      four doubles per operand held in a ymm register
 *
 * For a butterfly (a, b, w) the product is built elementwise as
 *      tr = wr*br - wi*bi
 *      ti = wr*bi + wi*br
 * using vmovddup / vunpckhpd to broadcast wr and wi and
 * vunpcklpd to re-interleave tr and ti again; then
 *      a' = a + t      b' = a - t
 *
 * Only SSE2 / AVX instructions are used, no other function is called.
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

        movq    %rdi, %rbx              /* n                  */
        movq    %rsi, %r12              /* tw                 */
        movq    %rcx, %r13              /* y                  */
        movq    %rdx, %r15              /* x (walking)        */

        /* ------------------------------------------------------- */
        /*  bit reversal :  y[bitrev(i)] = x[i]                      */
        /*  r is kept as the bit-reversed counter                    */
        /* ------------------------------------------------------- */
        xorl    %r9d, %r9d              /* i = 0                  */
        xorl    %r10d, %r10d            /* r = 0                  */
        movq    %rbx, %r8
        shrq    $1, %r8                 /* mask = n >> 1          */

.Lbitrev:
        cmpq    %rbx, %r9
        jge     .Lbitrev_end

        movq    %r10, %rax
        shlq    $4, %rax                /* 2*r complex = 16*r B   */
        vmovupd (%r15), %xmm0           /* x[i]                   */
        vmovupd %xmm0, (%r13,%rax)      /* y[r]                   */
        addq    $16, %r15

        /* r <- bitrev(i + 1)                                    */
        movq    %r8, %rax               /* moving mask            */
.Lbinc:
        testq   %rax, %rax
        jz      .Lbinc_end
        testq   %r10, %rax
        jz      .Lbinc_end
        xorq    %rax, %r10
        shrq    $1, %rax
        jmp     .Lbinc
.Lbinc_end:
        orq     %rax, %r10
        incq    %r9
        jmp     .Lbitrev
.Lbitrev_end:

        /* ------------------------------------------------------- */
        /*  stage len = 2 :  all butterflies use tw[0]              */
        /* ------------------------------------------------------- */
        cmpq    $2, %rbx
        jl      .Lreturn

        vmovupd     (%r12), %xmm0           /* w = [wr, wi]       */
        vmovddup    %xmm0, %xmm7            /* [wr, wr]           */
        vunpckhpd   %xmm0, %xmm0, %xmm6     /* [wi, wi]           */

        movq    %rbx, %r9
        shrq    $1, %r9                 /* n/2 butterflies        */
        movq    %r13, %r14              /* cursor                 */
.Lst2:
        vmovupd     (%r14), %xmm0           /* a = [ar, ai]       */
        vmovupd     16(%r14), %xmm1         /* b = [br, bi]       */
        vmovddup    %xmm1, %xmm2            /* [br, br]           */
        vunpckhpd   %xmm1, %xmm1, %xmm3     /* [bi, bi]           */
        vmulpd      %xmm7, %xmm2, %xmm4     /* wr * br            */
        vmulpd      %xmm6, %xmm3, %xmm5     /* wi * bi            */
        vsubpd      %xmm5, %xmm4, %xmm4     /* tr                 */
        vmulpd      %xmm7, %xmm3, %xmm3     /* wr * bi            */
        vmulpd      %xmm6, %xmm2, %xmm2     /* wi * br            */
        vaddpd      %xmm2, %xmm3, %xmm3     /* ti                 */
        vunpcklpd   %xmm3, %xmm4, %xmm5     /* t  = [tr, ti]      */
        vaddpd      %xmm5, %xmm0, %xmm2     /* a + t              */
        vsubpd      %xmm5, %xmm0, %xmm3     /* a - t              */
        vmovupd     %xmm2, (%r14)
        vmovupd     %xmm3, 16(%r14)
        addq    $32, %r14               /* next butterfly         */
        decq    %r9
        jnz     .Lst2

        /* ------------------------------------------------------- */
        /*  stages len = 4 .. n  (two butterflies per iteration)     */
        /* ------------------------------------------------------- */
        cmpq    $4, %rbx
        jl      .Lreturn

        movq    $4, %r14                /* len = 4                */
        movq    %rbx, %rbp
        shrq    $2, %rbp                /* step = n / len         */

.Llen:
        cmpq    %rbx, %r14
        jg      .Lreturn

        movq    %r14, %r15
        shrq    $1, %r15                /* half = len / 2         */
        movq    %rbp, %rax
        shlq    $4, %rax                /* gap  = 16 * step       */
        leaq    (%rax,%rax), %r8        /* winc = 32 * step       */

        xorl    %r9d, %r9d              /* s = 0                  */
.Ls:
        cmpq    %rbx, %r9
        jge     .Ls_end

        movq    %r9, %rsi
        shlq    $4, %rsi                /* 16 * s bytes           */
        leaq    (%r13,%rsi), %rdi       /* a = y + 2*s complexes  */
        leaq    (%rdi,%r14,8), %rsi     /* b = a + 8*len bytes    */
        movq    %r12, %rdx              /* w pointer              */
        movq    %r15, %rcx
        shrq    $1, %rcx                /* half / 2 iterations    */
.Lj:
        vmovupd     (%rdx), %xmm8           /* w for j            */
        vmovupd     (%rdx,%rax), %xmm9      /* w for j + 1        */
        vinsertf128 $1, %xmm9, %ymm8, %ymm8 /* W = [w0r w0i w1r w1i] */
        vmovddup    %ymm8, %ymm4            /* [w0r w0r w1r w1r]  */
        vunpckhpd   %ymm8, %ymm8, %ymm5     /* [w0i w0i w1i w1i]  */
        vmovupd     (%rdi), %ymm0           /* A = [a0, a1]       */
        vmovupd     (%rsi), %ymm1           /* B = [b0, b1]       */
        vmovddup    %ymm1, %ymm2            /* [b0r b0r b1r b1r]  */
        vunpckhpd   %ymm1, %ymm1, %ymm3     /* [b0i b0i b1i b1i]  */
        vmulpd      %ymm4, %ymm2, %ymm6     /* wr * br            */
        vmulpd      %ymm5, %ymm3, %ymm7     /* wi * bi            */
        vsubpd      %ymm7, %ymm6, %ymm6     /* tr                 */
        vmulpd      %ymm4, %ymm3, %ymm3     /* wr * bi            */
        vmulpd      %ymm5, %ymm2, %ymm2     /* wi * br            */
        vaddpd      %ymm2, %ymm3, %ymm3     /* ti                 */
        vunpcklpd   %ymm3, %ymm6, %ymm2     /* t = [tr0 ti0 tr1 ti1] */
        vaddpd      %ymm2, %ymm0, %ymm4     /* a + t              */
        vsubpd      %ymm2, %ymm0, %ymm6     /* a - t              */
        vmovupd     %ymm4, (%rdi)
        vmovupd     %ymm6, (%rsi)
        addq    $32, %rdi               /* next two a's           */
        addq    $32, %rsi               /* next two b's           */
        addq    %r8, %rdx               /* next two w's           */
        decq    %rcx
        jnz     .Lj

        addq    %r14, %r9               /* s += len               */
        jmp     .Ls
.Ls_end:
        addq    %r14, %r14              /* len *= 2               */
        shrq    $1, %rbp                /* step /= 2              */
        jmp     .Llen

.Lreturn:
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
