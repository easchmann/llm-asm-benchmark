    .text
    .p2align 4
    .globl  fft
    .type   fft, @function
/*
    void fft(long n, const double *tw, const double *x, double *y)

    rdi = n, rsi = tw, rdx = x, rcx = y
    Complex numbers are stored interleaved (re,im), so complex index i
    is at byte offset 16*i.

    Algorithm: standard iterative radix-2 DIT FFT.
      1) bit-reversal copy x -> y
      2) for len = 2,4,...,n combine sub-FFTs.  At stage len the twiddle
         for k is tw[k*step] with step = n/len (byte stride 16*step).
*/
fft:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    /* ---------------- bit-reversal copy: y[rev(j)] = x[j] ---------- */
    xor     %r9d, %r9d              /* r9 = rev(j) = 0               */
    mov     %rdi, %r11              /* r11 = loop counter = n        */
.Lcopy:
    vmovupd (%rdx), %xmm0           /* x[j] (re and im)              */
    mov     %r9, %rax
    shl     $4, %rax                /* 16*rev(j)                     */
    vmovupd %xmm0, (%rcx,%rax)
    /* next bit-reversed index:
       m = n/2; while (r & m) { r ^= m; m >>= 1; } r |= m;          */
    mov     %rdi, %r8
    shr     $1, %r8                 /* r8 = m                        */
.Lrev:
    test    %r8, %r9                /* r & m  (also exits when m==0) */
    jz      .Lrevd
    xor     %r8, %r9                /* clear that bit                */
    shr     $1, %r8
    jmp     .Lrev
.Lrevd:
    or      %r8, %r9                /* set first zero bit            */
    add     $16, %rdx
    dec     %r11
    jnz     .Lcopy

    /* ---------------- constants ----------------------------------- */
    mov     %rdi, %r14
    shl     $4, %r14                /* r14 = 16*n                    */
    lea     (%rcx,%r14), %r11       /* r11 = yend                    */
    lea     (%rsi,%rdi,8), %rbx     /* rbx = tw + 8*n  (twiddle end) */
    lea     (,%rdi,8), %r10         /* r10 = step_bytes = 8*n (len=2)*/
    mov     $32, %r8                /* r8  = len_bytes = 16*len      */
    cmp     %r14, %r8
    ja      .Ldone                  /* n == 1: copy already did the job */

    /* ---------------- stages len = 2,4,...,n ---------------------- */
.Lstage:
    mov     %r8, %r9
    shr     $1, %r9                 /* r9 = half_bytes = 8*len       */
    mov     %rsi, %rax              /* rax = twiddle pointer (k = 0) */
    mov     %rcx, %rdx              /* rdx = &y[k] for k = 0         */

.Lkloop:
    /* w = tw[k*step] */
    vmovupd (%rax), %xmm4           /* [wr wi]                       */
    vpermilpd $1, %xmm4, %xmm7      /* [wi wr]                       */

    mov     %rdx, %r12              /* r12 = &y[b+k]                 */
.Lbloop:
    lea     (%r12,%r9), %r13        /* r13 = &y[b+k+half]            */
    vmovupd (%r12), %xmm0           /* u                             */
    vmovupd (%r13), %xmm1           /* v = [vr vi]                   */
    vunpcklpd %xmm1, %xmm1, %xmm2   /* [vr vr]                       */
    vunpckhpd %xmm1, %xmm1, %xmm3   /* [vi vi]                       */
    vmulpd  %xmm4, %xmm2, %xmm2     /* [vr*wr  vr*wi]                */
    vmulpd  %xmm7, %xmm3, %xmm3     /* [vi*wi  vi*wr]                */
    vaddsubpd %xmm3, %xmm2, %xmm2   /* t = v*w = [vr*wr-vi*wi, vr*wi+vi*wr] */
    vaddpd  %xmm2, %xmm0, %xmm1     /* u + t                         */
    vsubpd  %xmm2, %xmm0, %xmm0     /* u - t                         */
    vmovupd %xmm1, (%r12)
    vmovupd %xmm0, (%r13)
    add     %r8, %r12               /* next block (b += len)         */
    cmp     %r11, %r12
    jb      .Lbloop

    add     %r10, %rax              /* next twiddle: += step_bytes   */
    add     $16, %rdx               /* next k                        */
    cmp     %rbx, %rax              /* half*step_bytes == 8*n always */
    jb      .Lkloop

    add     %r8, %r8                /* len *= 2                      */
    shr     $1, %r10                /* step /= 2                     */
    cmp     %r14, %r8
    jbe     .Lstage

.Ldone:
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
