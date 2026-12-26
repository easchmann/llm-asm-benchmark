/*
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * Iterative radix-2 decimation-in-time FFT.
 *
 * Arguments (System V):
 *   rdi = n    (power of two, >= 1)
 *   rsi = tw   (n/2 complex numbers, interleaved re/im; unused when n == 1)
 *   rdx = x    (n complex numbers, interleaved re/im)
 *   rcx = y    (n complex numbers, interleaved re/im, output)
 *
 * Each complex number occupies 16 bytes, so SSE/AVX 128-bit unaligned
 * moves handle one complex value at a time.
 *
 * The algorithm uses the identities
 *     w(m + n/2) = -w(m)          (given by the spec)
 *     w_{len}(m) = w(m * n/len)   (twiddle table for a stage)
 * so a butterfly with twiddle tw[j*step] computes
 *     lo = u + tw*v , hi = u - tw*v .
 */
    .text
    .globl  fft
    .type   fft, @function
fft:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ------------------------------------------------------------------
     * Bit-reversal permutation copy: y[bitrev(j)] = x[j]
     * r8 = j, r9 = bitrev(j)
     * ------------------------------------------------------------------ */
    xor     %r8d, %r8d              /* j   = 0 */
    xor     %r9d, %r9d              /* rev = 0 */
.Lcopy:
    mov     %r8, %rax
    shl     $4, %rax                /* 16*j */
    vmovupd (%rdx,%rax), %xmm0
    mov     %r9, %rax
    shl     $4, %rax                /* 16*rev */
    vmovupd %xmm0, (%rcx,%rax)
    inc     %r8
    cmp     %rdi, %r8
    jae     .Lcopy_done
    /* increment the bit-reversed counter rev (r9) */
    mov     %rdi, %r10
    shr     $1, %r10                /* bit = n/2 */
.Lrev:
    test    %r10, %r9
    jz      .Lrev_set
    xor     %r10, %r9               /* clear the set bit */
    shr     $1, %r10
    jmp     .Lrev
.Lrev_set:
    xor     %r10, %r9               /* set the first zero bit */
    jmp     .Lcopy
.Lcopy_done:

    /* ------------------------------------------------------------------
     * Butterfly stages.
     *   r12 = len  (size of the transform being built: 2,4,...,n)
     *   r13 = half = len/2
     *   r14 = step = n/len (stride into the twiddle table)
     *   r15 = i    (start of current block)
     *   rbx = j    (position inside the half block)
     *   rbp = j*step (twiddle index)
     * ------------------------------------------------------------------ */
    mov     $2, %r12                /* len = 2 */
    mov     %rdi, %r14
    shr     $1, %r14                /* step = n/2 */
.Lstage:
    cmp     %rdi, %r12
    ja      .Ldone                  /* loop while len <= n */
    mov     %r12, %r13
    shr     $1, %r13                /* half = len/2 */
    mov     %r13, %r10
    shl     $4, %r10                /* 16*half (byte offset) */
    xor     %r15d, %r15d            /* i = 0 */
.Lblock:
    xor     %ebx, %ebx              /* j = 0 */
    xor     %ebp, %ebp              /* twiddle index = 0 */
.Ljloop:
    /* load tw = (a,b) */
    mov     %rbp, %rax
    shl     $4, %rax
    vmovupd (%rsi,%rax), %xmm4      /* (a, b) */
    /* addresses of u = y[i+j] and v = y[i+j+half] */
    lea     (%r15,%rbx), %rax
    shl     $4, %rax                /* 16*(i+j) */
    lea     (%rax,%r10), %r11       /* 16*(i+j+half) */
    vmovupd (%rcx,%r11), %xmm5      /* v = (c, d) */
    vmovupd (%rcx,%rax), %xmm9      /* u */
    /* t = (a+bi)*(c+di) = (a*c - b*d, a*d + b*c) */
    vshufpd $0x00, %xmm4, %xmm4, %xmm6   /* (a, a) */
    vshufpd $0x03, %xmm4, %xmm4, %xmm7   /* (b, b) */
    vshufpd $0x01, %xmm5, %xmm5, %xmm8   /* (d, c) */
    vmulpd  %xmm5, %xmm6, %xmm6          /* (a*c, a*d) */
    vmulpd  %xmm8, %xmm7, %xmm7          /* (b*d, b*c) */
    vaddsubpd %xmm7, %xmm6, %xmm6        /* (ac-bd, ad+bc) = t */
    /* butterfly: y[i+j] = u + t ; y[i+j+half] = u - t */
    vaddpd  %xmm6, %xmm9, %xmm10
    vsubpd  %xmm6, %xmm9, %xmm11
    vmovupd %xmm10, (%rcx,%rax)
    vmovupd %xmm11, (%rcx,%r11)
    inc     %rbx
    add     %r14, %rbp              /* twiddle index += step */
    cmp     %r13, %rbx
    jb      .Ljloop
    add     %r12, %r15              /* i += len */
    cmp     %rdi, %r15
    jb      .Lblock
    shl     $1, %r12                /* len  *= 2 */
    shr     $1, %r14                /* step /= 2 */
    jmp     .Lstage
.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   fft, .-fft

    .section .note.GNU-stack,"",@progbits
