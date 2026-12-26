/* fft: iterative radix-2 decimation-in-time FFT, AVX/AVX2, x86-64 SysV
 *
 *   void fft(long n, const double *tw, const double *x, double *y)
 *     rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * Computes y[k] = sum_j x[j] * w(j*k mod n), where
 *   w(m) =  tw[m]        for 0 <= m < n/2
 *   w(m) = -tw[m-n/2]    for n/2 <= m < n
 * (so w is a formal n-th root of unity table: w(0)=1, w(m+n/2) = -w(m)).
 *
 * Algorithm:
 *   1) bit-reverse permutation copy x -> y, with the first butterfly
 *      stage (h = 1, twiddle w(0) = 1) fused in.
 *   2) log2(n)-1 further butterfly stages with half-block size
 *      h = 2,4,8,...,n/2.  Stage h reads twiddles tw[m*s], s = n/(2h),
 *      for m = 0..h-1; those indices are all < n/2, so no sign flips
 *      are ever needed.
 *
 * Complex multiply (b * w) on 2 packed complex numbers per ymm:
 *      b    = (br0,bi0,br1,bi1)
 *      wr   = (wr0,wr0,wr1,wr1)      vpermilpd $0x0
 *      wi   = (wi0,wi0,wi1,wi1)      vpermilpd $0xF
 *      bs   = (bi0,br0,bi1,br1)      vpermilpd $0x5
 *      res  = addsub(b*wr, bs*wi)
 *           = (br*wr - bi*wi, bi*wr + br*wi, ...)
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

    cmpq    $1, %rdi
    jne     .Lsetup

/* ---- n == 1: y[0] = x[0] ---- */
    vmovupd (%rdx), %xmm0
    vmovupd %xmm0, (%rcx)
    jmp     .Lepilogue

/* ---------------------------------------------------------------- */
/* phase 1: bit reversal copy + fused h = 1 butterfly stage          */
/*                                                                   */
/*   q    = n/2                                                      */
/*   for j = 0 .. q-1:                                               */
/*       r = bitreverse_{log2(n)-1}(j)                               */
/*       a = x[r] ; b = x[r+q]                                       */
/*       y[2j] = a+b ; y[2j+1] = a-b                                 */
/* ---------------------------------------------------------------- */
.Lsetup:
    movq    %rdi, %r8               /* q      = n/2            */
    shrq    $1, %r8
    movq    %r8, %r9                /* mask   = q/2            */
    shrq    $1, %r9
    movq    %r8, %rbp               /* qbytes = 16*q           */
    shlq    $4, %rbp
    xorl    %r10d, %r10d            /* r = 0                   */
    xorl    %r11d, %r11d            /* j = 0                   */

.Lperm:
    movq    %r10, %rax
    shlq    $4, %rax
    addq    %rdx, %rax              /* &x[r]                   */
    vmovupd (%rax), %xmm0           /* a                       */
    vmovupd (%rax,%rbp), %xmm1      /* b = x[r+q]              */
    vaddpd  %xmm1, %xmm0, %xmm2     /* a+b                     */
    vsubpd  %xmm1, %xmm0, %xmm3     /* a-b                     */
    vinsertf128 $1, %xmm3, %ymm2, %ymm2
    movq    %r11, %rax
    shlq    $5, %rax
    vmovupd %ymm2, (%rcx,%rax)      /* y[2j], y[2j+1]          */

    /* increment the (log2(n)-1)-bit reversed counter in r */
    movq    %r9, %rbx
.Lrevinc:
    xorq    %rbx, %r10
    testq   %rbx, %r10
    jnz     .Lrevdone
    shrq    $1, %rbx
    jnz     .Lrevinc
.Lrevdone:
    incq    %r11
    cmpq    %r8, %r11
    jb      .Lperm

/* ---------------------------------------------------------------- */
/* phase 2: butterfly stages h = 2, 4, ..., n/2                      */
/* ---------------------------------------------------------------- */
    movq    $2, %r12                /* h = 2                   */
    movq    %rdi, %r13              /* s = n/4 = n/(2h)        */
    shrq    $2, %r13

.Lstage:
    cmpq    %rdi, %r12              /* while (h < n)           */
    jae     .Ldone

    movq    %r12, %r14              /* hb = 16*h               */
    shlq    $4, %r14
    movq    %r13, %r15              /* sb = 16*s               */
    shlq    $4, %r15

    movq    %rcx, %rbx              /* p = y (block base)      */
    movq    %r13, %rbp              /* blocks = n/(2h) = s     */

    cmpq    $4, %r12
    jb      .Lblock2                /* h == 2 -> short path    */

/* ---- blocks with h >= 4: inner loop does 4 complex / iter ---- */
.Lblock4:
    movq    %rbx, %r8               /* pa = p                  */
    leaq    (%rbx,%r14), %r9        /* pb = p + hb             */
    movq    %rsi, %r10              /* pt = tw                 */
    movq    %r12, %r11              /* m = h                   */

.Linner4:
    /* ---- first pair of complex numbers ---- */
    vmovupd (%r10), %xmm2
    vinsertf128 $1, (%r10,%r15), %ymm2, %ymm2       /* w0,w1   */
    vmovupd (%r8), %ymm0                            /* a0,a1   */
    vmovupd (%r9), %ymm1                            /* b0,b1   */
    vpermilpd $0x0, %ymm2, %ymm3
    vpermilpd $0xF, %ymm2, %ymm4
    vpermilpd $0x5, %ymm1, %ymm5
    vmulpd  %ymm3, %ymm1, %ymm3
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddsubpd %ymm4, %ymm3, %ymm6                   /* b*w     */
    vaddpd  %ymm6, %ymm0, %ymm7
    vsubpd  %ymm6, %ymm0, %ymm8

    /* ---- second pair of complex numbers ---- */
    leaq    (%r10,%r15,2), %rax                     /* pt + 2*sb */
    vmovupd (%rax), %xmm12
    vinsertf128 $1, (%rax,%r15), %ymm12, %ymm12     /* w2,w3   */
    vmovupd 32(%r8), %ymm9
    vmovupd 32(%r9), %ymm10
    vpermilpd $0x0, %ymm12, %ymm13
    vpermilpd $0xF, %ymm12, %ymm14
    vpermilpd $0x5, %ymm10, %ymm15
    vmulpd  %ymm13, %ymm10, %ymm13
    vmulpd  %ymm14, %ymm15, %ymm14
    vaddsubpd %ymm14, %ymm13, %ymm11
    vaddpd  %ymm11, %ymm9, %ymm1
    vsubpd  %ymm11, %ymm9, %ymm2

    vmovupd %ymm7, (%r8)
    vmovupd %ymm1, 32(%r8)
    vmovupd %ymm8, (%r9)
    vmovupd %ymm2, 32(%r9)

    addq    $64, %r8
    addq    $64, %r9
    leaq    (%r10,%r15,4), %r10
    subq    $4, %r11
    jnz     .Linner4

    leaq    (%rbx,%r14,2), %rbx     /* p += 2*hb               */
    decq    %rbp
    jnz     .Lblock4
    jmp     .Lnextstage

/* ---- blocks with h == 2: exactly one 256-bit butterfly ---- */
.Lblock2:
    vmovupd (%rsi), %xmm2
    vinsertf128 $1, (%rsi,%r15), %ymm2, %ymm2       /* tw[0],tw[s] */
    vpermilpd $0x0, %ymm2, %ymm3
    vpermilpd $0xF, %ymm2, %ymm4

.Lb2loop:
    vmovupd (%rbx), %ymm0
    vmovupd (%rbx,%r14), %ymm1
    vpermilpd $0x5, %ymm1, %ymm5
    vmulpd  %ymm3, %ymm1, %ymm6
    vmulpd  %ymm4, %ymm5, %ymm7
    vaddsubpd %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm7
    vsubpd  %ymm6, %ymm0, %ymm8
    vmovupd %ymm7, (%rbx)
    vmovupd %ymm8, (%rbx,%r14)
    leaq    (%rbx,%r14,2), %rbx
    decq    %rbp
    jnz     .Lb2loop

.Lnextstage:
    addq    %r12, %r12              /* h *= 2                  */
    shrq    $1, %r13                /* s /= 2                  */
    jmp     .Lstage

.Ldone:
.Lepilogue:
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
