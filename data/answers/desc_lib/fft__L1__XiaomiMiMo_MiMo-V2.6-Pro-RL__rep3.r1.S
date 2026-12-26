        .text
        .globl  fft
        .type   fft, @function

/*
 * void fft(long n, const double *tw, const double *x, double *y);
 *
 * tw[m] = exp(-2*pi*i*m/n), 0 <= m < n/2   (interleaved re, im)
 * y[k]  = sum_j x[j] * exp(-2*pi*i*j*k/n)
 *
 * Plan:
 *   1) copy x into y in bit-reversed index order
 *   2) in-place radix-2 decimation-in-time butterfly stages, len = 2,4,...,n
 *        for every block of len elements:
 *          for j = 0 .. len/2-1:
 *            u       = y[base + j]
 *            t       = tw[j*n/len] * y[base + j + len/2]
 *            y[base + j]         = u + t
 *            y[base + j + len/2] = u - t
 *      Every twiddle index used is < n/2, so only enTRIES of tw[] are read.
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

        /* ---------- 1. bit-reversal copy: y[i] = x[bitrev(i)] ---------- */
        xorl    %r8d, %r8d              /* i = 0                       */
        xorl    %r9d, %r9d              /* j = bitrev(i)               */
.Lbr:
        leaq    (%r9,%r9), %rax         /* 2*j  (complex -> doubles)   */
        leaq    (%r8,%r8), %rdx         /* 2*i                         */
        vmovupd (%r14,%rax,8), %xmm0    /* loads one complex number    */
        vmovupd %xmm0, (%r15,%rdx,8)

        /* advance j to bitrev(i+1) */
        movq    %r12, %rax
        shrq    %rax                    /* m = n/2                     */
.Lbrstep:
        cmpq    %rax, %r9
        jb      .Lbrstep_done           /* j < m: ready                */
        subq    %rax, %r9               /* j -= m                      */
        shrq    %rax                    /* m >>= 1                     */
        jnz     .Lbrstep
.Lbrstep_done:
        addq    %rax, %r9               /* j += m                      */
        incq    %r8
        cmpq    %r12, %r8
        jb      .Lbr

        /* ---------- 2. in-place butterfly stages ---------------------- */
        movl    $2, %r8d                /* len     = 2                 */
        movq    %r12, %rax
        shlq    $3, %rax                /* twStr   = 16*(n/len) = 8*n  */
        movl    $32, %r10d              /* blkStr  = 16*len            */
        movq    %r12, %rbx
        shlq    $4, %rbx                /* total   = 16*n              */

.Lstage:
        cmpq    %r12, %r8
        ja      .Ldone                  /* len > n: finished           */
        movq    %r8, %r9
        shrq    %r9                     /* half = len/2                */
        xorl    %edx, %edx              /* block offset (bytes)        */

.Lbase:
        leaq    (%r15,%rdx), %rdi       /* pa = &y[base]               */
        movq    %r9, %rsi
        shlq    $4, %rsi
        addq    %rdi, %rsi              /* pb = &y[base + half]        */
        movq    %r13, %rcx              /* twiddle pointer             */
        cmpq    $2, %r9
        jb      .Lsc                    /* half == 1 -> one butterfly  */

        /* --- AVX: two butterflies (2 complex numbers = 4 doubles) ---- */
        movq    %r9, %r11
        shrq    $1, %r11                /* count = half/2              */
.Lvec:
        vmovupd (%rdi), %ymm0           /* A = (a0,a1)                 */
        vmovupd (%rsi), %ymm1           /* B = (b0,b1)                 */
        vmovupd (%rcx), %xmm2           /* w0                          */
        leaq    (%rcx,%rax), %rbp
        vmovupd (%rbp), %xmm3           /* w1                          */
        vinsertf128 $1, %xmm3, %ymm2, %ymm2     /* W = (w0,w1)         */
        leaq    (%rcx,%rax,2), %rcx     /* next twiddle pair           */

        vmulpd  %ymm2, %ymm1, %ymm3     /* (br*wr, bi*wi)              */
        vshufpd $0x5, %ymm3, %ymm3, %ymm4
        vsubpd  %ymm4, %ymm3, %ymm3     /* R = (Re, -Re)               */
        vshufpd $0x5, %ymm1, %ymm1, %ymm5       /* (bi, br)            */
        vmulpd  %ymm2, %ymm5, %ymm5     /* (bi*wr, br*wi)              */
        vshufpd $0x5, %ymm5, %ymm5, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5     /* S = (Im, Im)                */
        vblendpd $0x0a, %ymm5, %ymm3, %ymm7     /* T = B*W = (Re, Im)  */

        vaddpd  %ymm7, %ymm0, %ymm3     /* A + T                       */
        vsubpd  %ymm7, %ymm0, %ymm4     /* A - T                       */
        vmovupd %ymm3, (%rdi)
        vmovupd %ymm4, (%rsi)

        addq    $32, %rdi               /* one complex per 16 bytes    */
        addq    $32, %rsi
        decq    %r11
        jnz     .Lvec
        jmp     .Lbase_next

        /* --- SSE2: single butterfly (used when half == 1) ------------ */
.Lsc:
        vmovupd (%rsi), %xmm1           /* b                           */
        vmovupd (%rcx), %xmm2           /* w                           */
        vmulpd  %xmm2, %xmm1, %xmm3
        vshufpd $1, %xmm3, %xmm3, %xmm4
        vsubpd  %xmm4, %xmm3, %xmm3     /* R = (Re, -Re)               */
        vshufpd $1, %xmm1, %xmm1, %xmm5
        vmulpd  %xmm2, %xmm5, %xmm5
        vshufpd $1, %xmm5, %xmm5, %xmm6
        vaddpd  %xmm6, %xmm5, %xmm5     /* S = (Im, Im)                */
        vblendpd $2, %xmm5, %xmm3, %xmm7        /* T = b*w             */
        vmovupd (%rdi), %xmm0           /* a                           */
        vaddpd  %xmm7, %xmm0, %xmm3
        vsubpd  %xmm7, %xmm0, %xmm4
        vmovupd %xmm3, (%rdi)
        vmovupd %xmm4, (%rsi)

.Lbase_next:
        addq    %r10, %rdx              /* next block                  */
        cmpq    %rbx, %rdx
        jb      .Lbase

        shlq    %r8                     /* len   *= 2                  */
        shrq    %rax                    /* twStr /= 2                  */
        shlq    %r10                    /* blkStr *= 2                 */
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
