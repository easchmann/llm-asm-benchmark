/* void fft(long n, const double *tw, const double *x, double *y) */
    .text
    .globl  fft
    .type   fft, @function
    .p2align 4
fft:
    /* rdi = n, rsi = tw, rdx = x, rcx = y */
    push    %rbx

    /* ---- bit-reversed copy: y[bitrev(i)] = x[i] ---- */
    xor     %r8,  %r8               /* i = 0 */
    xor     %r9,  %r9               /* j = 0 (bit-reversed i) */
    mov     %rdi, %r10
    shr     $1,   %r10              /* r10 = highest bit value (n/2) */
.Lbr:
    lea     (%r8,%r8), %rax         /* 2*i */
    vmovups (%rdx,%rax,8), %xmm0    /* x[i]  (2 doubles) */
    lea     (%r9,%r9), %rax         /* 2*j */
    vmovups %xmm0, (%rcx,%rax,8)    /* y[j] */
    inc     %r8
    cmp     %rdi, %r8
    je      .Lbrdone
.Lbrinc:                            /* advance j in bit-reversed order */
    test    %r10, %r9
    jz      .Lbrset
    xor     %r10, %r9               /* clear this bit, try next lower */
    shr     $1, %r10
    jmp     .Lbrinc
.Lbrset:
    xor     %r10, %r9               /* set the first clear bit */
    mov     %rdi, %r10
    shr     $1, %r10
    jmp     .Lbr
.Lbrdone:

    /* ---- Cooley-Tukey stages: block size m = 2, 4, ..., n ---- */
    mov     $2, %r8                 /* m */
.Lstage:
    cmp     %rdi, %r8
    ja      .Ldone                  /* m > n -> finished */
    mov     %r8, %r9
    shr     $1, %r9                 /* half = m/2 */
    mov     %rdi, %rax
    xor     %edx, %edx
    div     %r8
    mov     %rax, %r10              /* stride = n/m */
    xor     %r11, %r11              /* a = block start */
.Lblock:
    xor     %rbx, %rbx              /* s = offset within block */
.Lvec:                              /* two butterflies (s, s+1) at once */
    lea     2(%rbx), %rax
    cmp     %r9, %rax
    jae     .Lscalar                /* s+1 >= half: only s < half valid, go scalar */
    mov     %rbx, %rax
    imul    %r10, %rax              /* k = s*stride */
    lea     (%rax,%rax), %rdx
    vmovups (%rsi,%rdx,8), %xmm1    /* w0 = tw[k] */
    lea     (%rax,%r10), %rdx       /* k1 = k + stride */
    lea     (%rdx,%rdx), %rdx
    vmovups (%rsi,%rdx,8), %xmm2    /* w1 = tw[k1] */
    vinsertf128 $1, %xmm2, %ymm1, %ymm0   /* W = (w0, w1) */
    lea     (%r11,%rbx), %rdx       /* i0 = a + s */
    shl     $1, %rdx                /* 2*i0 */
    vmovups (%rcx,%rdx,8), %ymm1    /* U = (u_s, u_s+1) */
    lea     (%rdx,%r9,2), %rax      /* 2*(i0+half) */
    vmovups (%rcx,%rax,8), %ymm2    /* V = (v_s, v_s+1) */
    vpermilpd $0x00, %ymm1, %ymm3   /* (vr_s, vi_s -> dup lo: (vr, vr, vr', vr')) */
    vpermilpd $0x55, %ymm1, %ymm4   /* dup hi: (vi, vi, vi', vi') */
    vpermilpd $0x05, %ymm0, %ymm5   /* swap each pair: (wi, wr, wi', wr') */
    vmulpd  %ymm0, %ymm3, %ymm6     /* (vr*wr, vi*wr, ...) */
    vmulpd  %ymm5, %ymm4, %ymm7     /* (vi*wi, vr*wi, ...) */
    vaddsubpd %ymm7, %ymm6, %ymm6   /* P = V*W complex product */
    vaddpd  %ymm6, %ymm1, %ymm3     /* U + P */
    vsubpd  %ymm6, %ymm1, %ymm4     /* U - P */
    vmovups %ymm3, (%rcx,%rdx,8)    /* y[i]       = u + P */
    vmovups %ymm4, (%rcx,%rax,8)    /* y[i+half]  = u - P */
    add     $2, %rbx
    jmp     .Lvec
.Lscalar:                           /* leftover single butterfly */
    cmp     %r9, %rbx
    jae     .Lnextblock
    mov     %rbx, %rax
    imul    %r10, %rax              /* k = s*stride */
    lea     (%rax,%rax), %rdx
    vmovups (%rsi,%rdx,8), %xmm0    /* w = tw[k] */
    lea     (%r11,%rbx), %rdx       /* i = a + s */
    shl     $1, %rdx
    vmovups (%rcx,%rdx,8), %xmm1    /* u-like V = y[i] */
    lea     (%rdx,%r9,2), %rax      /* 2*(i+half) */
    vmovups (%rcx,%rax,8), %xmm2    /* v = y[i+half] */
    vpermilpd $0x00, %xmm2, %xmm3   /* (vr, vr) */
    vpermilpd $0x01, %xmm2, %xmm4   /* (vi, vr) */
    vpermilpd $0x00, %xmm0, %xmm5   /* (wr, wr) */
    vpermilpd $0x01, %xmm0, %xmm6   /* (wi, wi) */
    vmulpd  %xmm5, %xmm3, %xmm3     /* (vr*wr, vr*wr) */
    vmulpd  %xmm6, %xmm4, %xmm4     /* (vi*wi, vr*wi) */
    vaddsubpd %xmm4, %xmm3, %xmm6   /* P = v*w */
    vaddpd  %xmm6, %xmm1, %xmm3     /* u + P */
    vsubpd  %xmm6, %xmm1, %xmm4     /* u - P */
    vmovups %xmm3, (%rcx,%rdx,8)    /* y[i]      = u + P */
    vmovups %xmm4, (%rcx,%rax,8)    /* y[i+half] = u - P */
    inc     %rbx
    jmp     .Lscalar
.Lnextblock:
    add     %r8, %r11
    cmp     %rdi, %r11
    jb      .Lblock                 /* a < n: next block */
    shl     $1, %r8
    jmp     .Lstage
.Ldone:
    vzeroupper
    pop     %rbx
    ret

    .size fft, .-fft
