/* ================================================================
 *  void fft(long n, const double *tw, const double *x, double *y)
 *
 *  Arguments (System V):
 *      %rdi = n      number of complex values, power of two, >= 1
 *      %rsi = tw     tw[m] = exp(-2*pi*i*m/n),  m = 0 .. n/2-1
 *      %rdx = x      input,  2*n doubles (re,im interleaved)
 *      %rcx = y      output, 2*n doubles (re,im interleaved)
 *
 *  Computes, without normalisation,
 *      y[k] = sum_{j=0}^{n-1} x[j] * exp(-2*pi*i*j*k/n)
 *
 *  Algorithm: iterative radix-2 decimation-in-time Cooley-Tukey.
 *
 *    1) copy x -> y with bit-reversal:  y[i] = x[bitrev_n(i)]
 *    2) len = 2 stage: adjacent pairs in y
 *    3) len = 4, 8, ... , n stages:
 *           half = len/2,  step = n/len
 *           for each block base = 0, len, 2*len, ...
 *             for j = 0 .. half-1
 *                t = tw[j*step]
 *                u = y[base+j],  v = y[base+half+j]*t
 *                y[base+j]      = u + v
 *                y[base+half+j] = u - v
 *         The inner loop runs two complex numbers (one AVX register)
 *         per iteration; half is even for len >= 4 so there is no tail.
 *
 *  Uses SSE2 + AVX/AVX2 (no AVX-512), calls nothing.
 * ================================================================ */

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

    movq    %rcx, %r14              /* y  = %r14   */
    movq    %rsi, %r13              /* tw = %r13   */
    movq    %rdi, %r15              /* n  = %r15   */
                                    /* x  = %rdx   */

    /* ---------------- n == 1 : trivial copy ---------------- */
    cmpq    $1, %r15
    jl      .Lret                   /* defensive: n <= 0 */
    jg      .Lbitrev
    vmovupd (%rdx), %xmm0
    vmovupd %xmm0, (%r14)
    jmp     .Lret

/* --------------------------------------------------------------
 *  bit-reversed copy :  y[i] = x[bitrev_n(i)] ,  i = 0 .. n-1
 *
 *  The reversed index is kept as a byte offset (16 * index) and is
 *  updated incrementally with the classic "reversed counter":
 *
 *      m = n/2
 *      while (m != 0 && (r & m)) { r ^= m; m >>= 1; }
 *      r ^= m                       /* gives bitrev(i+1) from bitrev(i)
 *
 *  With all values scaled by 16, m "shuts off" as soon as it drops
 *  below 16, hence the plain byte comparison with 16.
 * -------------------------------------------------------------- */
.Lbitrev:
    movq    %r15, %rbp
    shlq    $3, %rbp                /* 8n = 16*(n/2), initial mask     */
    xorq    %rbx, %rbx              /* byte offset of x[bitrev]        */
    movq    %r14, %rdi              /* write pointer into y            */
    movq    %r15, %rcx              /* n iterations                    */

.Lcopyloop:
    vmovupd (%rdx, %rbx), %xmm0
    vmovupd %xmm0, (%rdi)
    addq    $16, %rdi

    movq    %rbp, %r9               /* m (scaled)                      */
.Lfliploop:
    cmpq    $16, %r9                /* m == 0 in complex units?        */
    jb      .Lflipend
    testq   %r9, %rbx
    jz      .Lflipxor
    xorq    %r9, %rbx
    shrq    $1, %r9
    jmp     .Lfliploop
.Lflipxor:
    xorq    %r9, %rbx               /* r ^= m                          */
.Lflipend:
    decq    %rcx
    jnz     .Lcopyloop

/* --------------------------------------------------------------
 *  first stage (len = 2): adjacent pairs, twiddle = 1
 * -------------------------------------------------------------- */
    movq    %r15, %r9
    shlq    $4, %r9                 /* 16n bytes                       */
    leaq    (%r14, %r9), %rax       /* end of y                        */
    movq    %r14, %rdi

.Lstage2:
    vmovupd (%rdi), %xmm0           /* u                               */
    vmovupd 16(%rdi), %xmm1         /* v                               */
    vmovapd %xmm0, %xmm2
    vaddpd  %xmm1, %xmm0, %xmm0     /* u + v                           */
    vsubpd  %xmm1, %xmm2, %xmm2     /* u - v                           */
    vmovupd %xmm0, (%rdi)
    vmovupd %xmm2, 16(%rdi)
    addq    $32, %rdi
    cmpq    %rax, %rdi
    jb      .Lstage2

/* --------------------------------------------------------------
 *  remaining stages:  len = 4, 8, 16, ... , n
 *
 *    %r12 = len                       (complex numbers)
 *    %r11 = n / len  (number of blocks in this stage)
 *    %r10 = 16 * (n/len) = twiddle stride in bytes
 *    %r8  = 8 * len  = byte distance u <-> v
 * -------------------------------------------------------------- */
    movq    $4, %r12                /* len                             */
    movq    %r15, %r11
    shrq    $2, %r11                /* blocks = n/len at len = 4       */

.Llenloop:
    cmpq    %r15, %r12
    ja      .Ldone

    leaq    (,%r12,8), %r8          /* 8*len bytes                     */
    movq    %r11, %r10
    shlq    $4, %r10                /* twiddle stride, bytes           */
    movq    %r14, %rbx              /* start of the current block      */
    movq    %r11, %rcx              /* blocks left                     */

.Lblockloop:
    movq    %rbx, %rdi              /* u = y[base + j]                 */
    leaq    (%rbx, %r8), %rbp       /* v = y[base + half + j]          */
    movq    %r13, %r9               /* tw[j*step]                      */
    movq    %r12, %rax
    shrq    $2, %rax                /* len/4 vector iterations         */

.Linner:
    vmovupd (%rdi), %ymm0           /* u : two complex numbers         */
    vmovupd (%rbp), %ymm1           /* v : two complex numbers         */
    vmovupd (%r9), %xmm2            /* t(j)                            */
    vmovupd (%r9, %r10), %xmm3      /* t(j+1)  = tw[(j+1)*step]        */
    vinsertf128 $0x1, %xmm3, %ymm2, %ymm2
    vpermilpd $0x00, %ymm2, %ymm3   /* [t0.re,t0.re,t1.re,t1.re]       */
    vpermilpd $0x55, %ymm2, %ymm4   /* [t0.im,t0.im,t1.im,t1.im]       */
    vpermilpd $0x11, %ymm1, %ymm5   /* v with re/im swapped            */
    vmulpd  %ymm3, %ymm1, %ymm1     /* v.re*t.re , v.im*t.re           */
    vmulpd  %ymm4, %ymm5, %ymm5     /* v.im*t.im , v.re*t.im           */
    vaddsubpd %ymm5, %ymm1, %ymm1   /* p = v * t                       */
    vaddpd  %ymm1, %ymm0, %ymm2     /* u + p                           */
    vsubpd  %ymm1, %ymm0, %ymm0     /* u - p                           */
    vmovupd %ymm2, (%rdi)
    vmovupd %ymm0, (%rbp)
    addq    $32, %rdi
    addq    $32, %rbp
    leaq    (%r9, %r10, 2), %r9     /* next j, j advanced by 2         */
    decq    %rax
    jnz     .Linner

    movq    %r12, %rax
    shlq    $4, %rax                /* 16*len bytes                    */
    addq    %rax, %rbx              /* next block                      */
    decq    %rcx
    jnz     .Lblockloop

    addq    %r12, %r12              /* len *= 2                        */
    shrq    $1, %r11                /* blocks /= 2                     */
    jmp     .Llenloop

.Ldone:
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

    .section .note.GNU-stack,"",@progbits
