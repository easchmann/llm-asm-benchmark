/* --------------------------------------------------------------
 *  void fft(long n, const double *tw, const double *x, double *y)
 *
 *  n   : number of complex values, power of two, >= 1      -> %rdi
 *  tw  : tw[m] = exp(-2*pi*i*m/n),  m = 0 .. n/2-1        -> %rsi
 *  x   : input  array, 2*n doubles (re,im interleaved)    -> %rdx
 *  y   : output array, 2*n doubles (re,im interleaved)    -> %rcx
 *
 *  y[k] = sum_{j=0}^{n-1} x[j] * exp(-2*pi*i*j*k/n)   (no normalisation)
 *
 *  Radix-2 decimation-in-time, out of place:
 *    - the first stage (len = 2) is fused with the bit-reversed copy of x
 *    - the remaining log2(n)-1 stages run in place on y, using the first
 *      n/2 twiddles with stride n/len (indices (j*n/len) stay < n/2).
 *  AVX butterflies: two complex numbers per inner iteration.
 * -------------------------------------------------------------- */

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

    movq    %rdi, %r15              /* n            */
    movq    %rsi, %r13              /* tw           */
    movq    %rdx, %rdi              /* x            */
    movq    %rcx, %r14              /* y            */

    /* ------------- n <= 1 : plain copy ------------- */
    cmpq    $1, %r15
    jg      .Lstage1
    testq   %r15, %r15
    jle     .Lret
    vmovupd (%rdi), %xmm0
    vmovupd %xmm0, (%r14)
    jmp     .Lret

/* --------------------------------------------------------------
 *  stage 1 (len = 2) fused with the bit-reversed copy x -> y:
 *
 *    for k = 0 .. n/2-1, with m = bit_reverse_{n/2}(k):
 *        u = x[m],  v = x[m + n/2]
 *        y[2k] = u + v,  y[2k+1] = u - v
 *
 *  (a[2k], a[2k+1]) of the bit-reversed input are (x[m], x[m+n/2]),
 *  so the length-2 stage is free of twiddles.
 * -------------------------------------------------------------- */
.Lstage1:
    movq    %r15, %rsi
    shrq    $1, %rsi                /* n/2 repetitions                  */
    movq    %r15, %rbp
    shlq    $3, %rbp                /* 8n                               */
    leaq    (%rdi, %rbp), %rbp      /* &x[n/2]                          */
    movq    %r15, %rbx              /* top bit of the reversed counter  */
    shrq    $2, %rbx
    shlq    $4, %rbx                /* 16 * ((n/2) >> 1)                */
    xorq    %r8, %r8                /* byte offset of x[m] = 16*m       */
    xorq    %rax, %rax              /* write pointer into y             */

.Lstage1loop:
    vmovupd (%rdi, %r8), %xmm0      /* u = x[m]                         */
    vmovupd (%rbp, %r8), %xmm1      /* v = x[m + n/2]                   */
    vmovapd %xmm0, %xmm2
    vaddpd  %xmm1, %xmm0, %xmm0     /* u + v  -> y[2k]                  */
    vsubpd  %xmm1, %xmm2, %xmm2     /* u - v  -> y[2k+1]                */
    vmovupd %xmm0, (%rax)
    vmovupd %xmm2, 16(%rax)
    addq    $32, %rax

    /* next m in bit-reversed order (values held scaled by 16)        */
    movq    %rbx, %rdx
.Lstage1rev:
    testq   %rdx, %r8
    jz      .Lstage1revset
    xorq    %rdx, %r8
    shrq    $1, %rdx
    jmp     .Lstage1rev
.Lstage1revset:
    xorq    %rdx, %r8
    decq    %rsi
    jnz     .Lstage1loop

/* --------------------------------------------------------------
 *  remaining stages: len = 4, 8, 16, ... , n
 *
 *    half = len/2 ,  step = n/len
 *    for every block, for j = 0 .. half-1:
 *        t = tw[j*step]
 *        p = y[base+half+j] * t
 *        y[base+j]       = y[base+j] + p
 *        y[base+half+j]  = y[base+j] - p
 * -------------------------------------------------------------- */
    movq    $4, %r12                /* len (in complex numbers)         */
    movq    %r15, %r10
    shlq    $2, %r10                /* 16*step, step = n/len at len = 4 */
    movq    %r15, %rbx
    shlq    $4, %rbx
    addq    %r14, %rbx              /* end of y, byte pointer           */

.Llenloop:
    cmpq    %r15, %r12
    ja      .Lend

    movq    %r14, %r9               /* start of the current block       */
.Lblockloop:
    cmpq    %rbx, %r9
    jae     .Lnoblock

    movq    %r9, %rdi               /* u = y[base + j]                  */
    leaq    (%r9, %r12, 8), %rbp    /* v = y[base + half + j]           */
    movq    %r13, %rcx              /* tw[j*step]                       */
    movq    %r12, %rax
    shrq    $2, %rax                /* half/2 vector iterations         */

.Lxloop:
    vmovupd (%rdi), %ymm0           /* u  : 2 complex                   */
    vmovupd (%rbp), %ymm1           /* v  : 2 complex                   */
    vmovupd (%rcx), %xmm2           /* t(j)                             */
    vmovupd (%rcx, %r10), %xmm3     /* t(j+1)                           */
    vinsertf128 $0x1, %xmm3, %ymm2, %ymm2
    vpermilpd $0x00, %ymm2, %ymm3   /* t_re                             */
    vpermilpd $0x0f, %ymm2, %ymm4   /* t_im                             */
    vpermilpd $0x11, %ymm1, %ymm5   /* v with re/im exchanged           */
    vmulpd  %ymm3, %ymm1, %ymm1     /* v_re*t_re , v_im*t_re            */
    vmulpd  %ymm4, %ymm5, %ymm5     /* v_im*t_im , v_re*t_im            */
    vaddsubpd %ymm5, %ymm1, %ymm1   /* p = v * t                        */
    vaddpd  %ymm1, %ymm0, %ymm2     /* u + p                            */
    vsubpd  %ymm1, %ymm0, %ymm0     /* u - p                            */
    vmovupd %ymm2, (%rdi)
    vmovupd %ymm0, (%rbp)
    addq    $32, %rdi
    addq    $32, %rbp
    leaq    (%rcx, %r10, 2), %rcx
    decq    %rax
    jnz     .Lxloop

    movq    %r12, %rax
    shlq    $4, %rax
    addq    %rax, %r9               /* next block                       */
    jmp     .Lblockloop

.Lnoblock:
    addq    %r12, %r12              /* len *= 2                         */
    shrq    $1, %r10                /* step /= 2                        */
    jmp     .Llenloop

.Lend:
    vzeroupper
.Lret:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   fft, .-fft
