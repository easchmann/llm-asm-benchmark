/* call-id: 718985 */
/* fft: iterative radix-2 DIT Cooley-Tukey FFT.
 *
 * void fft(long n, const double *tw, const double *x, double *y)
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * Phase 1: bit-reverse copy x -> y.
 * Stage len=2: butterflies y[c] +- y[c+1] (twiddle = 1).
 * Stages len=4..n: for each block base b, j in [0,len/2):
 *     u = y[b+j];  t = y[b+j+len/2] * tw[j*(n/len)];
 *     y[b+j] = u + t;  y[b+j+len/2] = u - t;
 * Two consecutive butterflies (j = 2k, 2k+1) per YMM iteration.
 */
    .text
    .globl  fft
    .type   fft, @function
    .p2align 4
fft:
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ---------------- bit-reversed copy x -> y ---------------- */
    xor     %eax, %eax          /* i = 0 (complex index)      */
    xor     %r8d, %r8d          /* rev = 0 (complex index)    */
.Lcopy:
    leaq    (%rax,%rax), %r9    /* byte index of x[i]         */
    vmovupd (%rdx,%r9,8), %xmm0
    leaq    (%r8,%r8), %r9      /* byte index of y[rev]       */
    vmovupd %xmm0, (%rcx,%r9,8)
    inc     %rax
    mov     %rdi, %r9
    shr     $1, %r9             /* m = n>>1                   */
.Ladv:
    test    %r9, %r9
    jz      .Lsetbit
    test    %r8, %r9
    jz      .Lsetbit
    xor     %r9, %r8            /* rev ^= m                   */
    shr     $1, %r9             /* m >>= 1                    */
    jmp     .Ladv
.Lsetbit:
    or      %r9, %r8            /* rev |= m                   */
    cmp     %rdi, %rax
    jb      .Lcopy

    /* ---------------- stage len = 2 : y[c] +- y[c+1] ---------------- */
    cmp     $1, %rdi
    je      .Ldone
    leaq    (%rdi,%rdi), %r10   /* 2n doubles                 */
    xor     %r9d, %r9d
.Ls2:
    vmovupd (%rcx,%r9,8), %ymm0     /* a = (pr, pi, qr, qi)       */
    vperm2f128 $1, %ymm0, %ymm0, %ymm1   /* b = (qr, qi, pr, pi)  */
    vaddpd  %ymm1, %ymm0, %ymm2     /* (p+q, q+p)                 */
    vsubpd  %ymm1, %ymm0, %ymm3     /* (p-q, q-p)                 */
    vperm2f128 $0x20, %ymm3, %ymm2, %ymm0   /* (sum, diff)        */
    vmovupd %ymm0, (%rcx,%r9,8)
    add     $4, %r9
    cmp     %r10, %r9
    jb      .Ls2

    /* ---------------- stages len = 4, 8, ..., n ---------------- */
    mov     $4, %r10
    cmp     %rdi, %r10
    ja      .Ldone
.Lstg:
    mov     %rdi, %rax
    xor     %edx, %edx
    div     %r10                /* wstep = n/len              */
    leaq    (%rax,%rax), %r12   /* 2*wstep (double units)     */
    leaq    (%r12,%r12), %r15   /* 4*wstep (double units)     */
    xor     %r11d, %r11d        /* b = 0 (block base)         */
.Lblk:
    leaq    (%r11,%r11), %r9    /* u double index = 2b        */
    mov     %r10, %rax
    shr     $2, %rax            /* pairs = len/4              */
    xor     %r14d, %r14d        /* tw double index = 0        */
.Lin:
    vmovupd (%rcx,%r9,8), %ymm0     /* u  = (p_j, p_{j+1})        */
    leaq    (%r9,%r10), %rdx        /* tp double index = u + len  */
    vmovupd (%rcx,%rdx,8), %ymm1    /* tp = (t_j, t_{j+1})        */
    vmovupd (%rsi,%r14,8), %xmm2    /* w0 = tw[j*wstep]           */
    leaq    (%r14,%r12), %r13       /* w1 double index            */
    vinsertf128 $1, (%rsi,%r13,8), %ymm2, %ymm2 /* w = (w0, w1)   */
    vpermilpd $5, %ymm2, %ymm4      /* (wi, wr) per complex       */
    vmulpd  %ymm2, %ymm1, %ymm5     /* (tr*wr, ti*wi, ...)        */
    vmulpd  %ymm4, %ymm1, %ymm6     /* (tr*wi, ti*wr, ...)        */
    vunpcklpd %ymm6, %ymm5, %ymm1   /* A = (tr wr, tr wi)         */
    vunpckhpd %ymm6, %ymm5, %ymm6   /* B = (ti wi, ti wr)         */
    vaddsubpd %ymm6, %ymm1, %ymm1   /* A-B0, A+B1 = t (complex)   */
    vaddpd  %ymm1, %ymm0, %ymm4     /* u + t                      */
    vsubpd  %ymm1, %ymm0, %ymm5     /* u - t                      */
    vmovupd %ymm4, (%rcx,%r9,8)
    vmovupd %ymm5, (%rcx,%rdx,8)
    add     $4, %r9
    add     %r15, %r14
    dec     %rax
    jnz     .Lin
    add     %r10, %r11
    cmp     %rdi, %r11
    jb      .Lblk
    add     %r10, %r10
    cmp     %rdi, %r10
    jbe     .Lstg
.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret
    .size   fft, .-fft
