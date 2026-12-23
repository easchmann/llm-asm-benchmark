/* ================================================================
 *  void fft(long n, const double *tw, const double *x, double *y)
 *
 *  System V AMD64:
 *      %rdi = n    number of complex samples, power of two, >= 1
 *      %rsi = tw   tw[m] = exp(-2*pi*i*m/n),  m = 0 .. n/2-1
 *      %rdx = x    input  array, 2*n doubles (re,im interleaved)
 *      %rcx = y    output array, 2*n doubles (re,im interleaved)
 *
 *  Computes (no normalisation):
 *      y[k] = sum_{j=0}^{n-1} x[j] * exp(-2*pi*i*j*k/n)
 *
 *  Algorithm: iterative radix-2 decimation-in-time Cooley-Tukey
 * ------------------------------------------------------------------
 *  1) bit-reversed copy  y[i] = x[bitrev(i)]
 *  2) stage of length 2 (twiddle = 1)
 *  3) stages len = 4, 8, ... , n:
 *         half = len/2,  step = n/len
 *         for base = 0, len, 2*len, ...
 *           for j = 0 .. half-1
 *              t = tw[j*step]
 *              u = y[base + j]
 *              v = y[base + half + j] * t
 *              y[base + j]        = u + v
 *              y[base + half + j] = u - v
 *     The inner loop performs two complex butterflies per iteration
 *     (one 256-bit vector per operand); half is even for len >= 4.
 * ------------------------------------------------------------------
 *  Complex multiply used in the inner loop (v = [vr,vi], t = [tr,ti]):
 *
 *      lane0 = [v0r,v0i] , lane1 = [v1r,v1i]
 *      a = v * tr_bcast          = [v0r*tr0, v0i*tr0, v1r*tr1, v1i*tr1]
 *      b = v_swapped * ti_bcast  = [v0i*ti0, v0r*ti0, v1i*ti1, v1r*ti1]
 *      p = vaddsubpd(a,b)        = [a0-b0, a1+b1, a2-b2, a3+b3]
 *        = [vr*tr - vi*ti , vi*tr + vr*ti]
 *
 *  Only SSE2 / AVX / AVX2 instructions are used; nothing is called.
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

    movq    %rdi, %r15              /* n                         */
    movq    %rsi, %r13              /* tw                        */
    movq    %rcx, %r14              /* y                         */
                                    /* %rdx = x                  */

    /* ---------------------- n == 1 : just copy ---------------------- */
    cmpq    $1, %r15
    jl      .Lret                   /* defensive: n <= 0         */
    jg      .Lbitrev
    vmovupd (%rdx), %xmm0
    vmovupd %xmm0, (%r14)
    jmp     .Lret

/* --------------------------------------------------------------
 *  bit-reversed copy :  y[i] = x[bitrev(i)] ,  i = 0 .. n-1
 *
 *  The reversed index is maintained as a byte offset (16 * index)
 *  and is updated with the classic "reversed counter":
 *
 *      m = n/2
 *      while (m != 0 && (r & m)) { r ^= m; m >>= 1; }
 *      r ^= m          (don't care when m == 0, i.e. i == n-1)
 *
 *  All values are scaled by 16, so "m == 0" is exactly "m < 16".
 * -------------------------------------------------------------- */
.Lbitrev:
    movq    %r15, %rbp
    shlq    $3, %rbp                /* 8n = 16*(n/2), initial mask   */
    xorq    %rbx, %rbx              /* byte offset of x[bitrev(i)]   */
    movq    %r14, %rdi              /* write pointer into y          */
    movq    %r15, %rcx              /* n iterations                  */

.Lcopy:
    vmovupd (%rdx, %rbx), %xmm0
    vmovupd %xmm0, (%rdi)
    addq    $16, %rdi

    movq    %rbp, %r9               /* m (byte-scaled)               */
.Lflip:
    cmpq    $16, %r9                /* m == 0 ?                      */
    jb      .Lflipdone
    testq   %r9, %rbx
    jz      .Lflipxor
    xorq    %r9, %rbx
    shrq    $1, %r9
    jmp     .Lflip
.Lflipxor:
    xorq    %r9, %rbx               /* r ^= m                        */
.Lflipdone:
    decq    %rcx
    jnz     .Lcopy

/* --------------------------------------------------------------
 *  first stage (len = 2): adjacent pairs, twiddle = 1
 * -------------------------------------------------------------- */
    movq    %r15, %r9
    shlq    $4, %r9                 /* 16n bytes                     */
    leaq    (%r14, %r9), %rax       /* end of y                      */
    movq    %r14, %rdi

.Lstage2:
    vmovupd (%rdi), %xmm0           /* u                             */
    vmovupd 16(%rdi), %xmm1         /* v                             */
    vmovapd %xmm0, %xmm2
    vaddpd  %xmm1, %xmm0, %xmm0     /* u + v                         */
    vsubpd  %xmm1, %xmm2, %xmm2     /* u - v                         */
    vmovupd %xmm0, (%rdi)
    vmovupd %xmm2, 16(%rdi)
    addq    $32, %rdi
    cmpq    %rax, %rdi
    jb      .Lstage2

/* --------------------------------------------------------------
 *  remaining stages:  len = 4, 8, 16, ... , n
 *
 *    %r12 = len                    (complex numbers)
 *    %r11 = n / len                (number of blocks in this stage)
 *    %r10 = 16 * (n/len)           (twiddle stride in bytes)
 *    %r8  = 8 * len                (byte distance u <-> v)
 * -------------------------------------------------------------- */
    movq    $4, %r12                /* len                           */
    movq    %r15, %r11
    shrq    $2, %r11                /* blocks = n/len at len = 4     */

.Llen:
    cmpq    %r15, %r12
    ja      .Ldone

    leaq    (,%r12,8), %r8          /* 8*len bytes                   */
    movq    %r11, %r10
    shlq    $4, %r10                /* twiddle stride, bytes         */
    movq    %r14, %rbx              /* start of the current block    */
    movq    %r11, %rcx              /* blocks left                   */

.Lblock:
    movq    %rbx, %rdi              /* u = y[base + j]               */
    leaq    (%rbx, %r8), %rbp       /* v = y[base + half + j]        */
    movq    %r13, %r9               /* tw pointer                    */
    movq    %r12, %rax
    shrq    $2, %rax                /* len/4 vector iterations       */

.Linner:
    vmovupd (%rdi), %ymm0           /* u : [u0r,u0i,u1r,u1i]         */
    vmovupd (%rbp), %ymm1           /* v : [v0r,v0i,v1r,v1i]         */
    vmovupd (%r9), %xmm2            /* tw[j*step]                    */
    vmovupd (%r9, %r10), %xmm3      /* tw[(j+1)*step]                */
    vinsertf128 $1, %xmm3, %ymm2, %ymm2     /* t : [t0r,t0i,t1r,t1i] */
    vpermilpd $0x00, %ymm2, %ymm3   /* [t0r,t0r,t1r,t1r]             */
    vpermilpd $0x0F, %ymm2, %ymm4   /* [t0i,t0i,t1i,t1i]             */
    vpermilpd $0x55, %ymm1, %ymm5   /* [v0i,v0r,v1i,v1r]             */
    vmulpd  %ymm3, %ymm1, %ymm1     /* [v0r*tr, v0i*tr, ...]         */
    vmulpd  %ymm4, %ymm5, %ymm5     /* [v0i*ti, v0r*ti, ...]         */
    vaddsubpd %ymm5, %ymm1, %ymm1   /* p = v * t                     */
    vaddpd  %ymm1, %ymm0, %ymm2     /* u + p                         */
    vsubpd  %ymm1, %ymm0, %ymm0     /* u - p                         */
    vmovupd %ymm2, (%rdi)
    vmovupd %ymm0, (%rbp)
    addq    $32, %rdi
    addq    $32, %rbp
    leaq    (%r9, %r10, 2), %r9     /* two complex numbers further   */
    decq    %rax
    jnz     .Linner

    movq    %r12, %rax
    shlq    $4, %rax                /* 16*len bytes                  */
    addq    %rax, %rbx              /* next block                    */
    decq    %rcx
    jnz     .Lblock

    addq    %r12, %r12              /* len *= 2                      */
    shrq    $1, %r11                /* blocks /= 2                   */
    jmp     .Llen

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
