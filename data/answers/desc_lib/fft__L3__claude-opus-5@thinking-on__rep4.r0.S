/* call-id: 656040 */
/* void fft(long n, const double *tw, const double *x, double *y)
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * Iterative radix-2 decimation-in-time FFT.
 *   1) copy x -> y applying the bit-reversal permutation
 *   2) for len = 2,4,...,n:  h = len/2, stride = n/len
 *        for each block base b (step len), for j in [0,h):
 *            w = tw[j*stride]
 *            u = y[b+j]; v = y[b+j+h]*w
 *            y[b+j] = u+v;  y[b+j+h] = u-v
 */

    .text
    .globl  fft
    .type   fft, @function
fft:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    cmp     $1, %rdi
    jne     .Lbig

    /* n == 1: y[0] = x[0] */
    vmovupd (%rdx), %xmm0
    vmovupd %xmm0, (%rcx)
    jmp     .Lret

.Lbig:
    /* ---- bit-reversal permuted copy: y[i] = x[rev(i)] ---- */
    xor     %r8, %r8                /* i */
    xor     %r9, %r9                /* j = rev(i) */
.Lbr:
    mov     %r9, %r10
    shl     $4, %r10                /* 16*j */
    vmovupd (%rdx,%r10), %xmm0
    mov     %r8, %r11
    shl     $4, %r11                /* 16*i */
    vmovupd %xmm0, (%rcx,%r11)

    /* bit-reversed increment of j (most-significant-bit carry chain) */
    mov     %rdi, %rax
    shr     $1, %rax                /* bit = n>>1 */
.Lbinc:
    test    %rax, %r9
    jz      .Lbinc_done
    xor     %rax, %r9
    shr     $1, %rax
    jmp     .Lbinc
.Lbinc_done:
    or      %rax, %r9

    inc     %r8
    cmp     %rdi, %r8
    jb      .Lbr

    /* r15 = end pointer = y + 16*n */
    mov     %rdi, %r15
    shl     $4, %r15
    add     %rcx, %r15

    /* ---- stage len = 2 (twiddle is 1) ---- */
    mov     %rcx, %r11
.Ls2:
    vmovupd (%r11), %xmm0           /* u */
    vmovupd 16(%r11), %xmm1         /* v */
    vaddpd  %xmm1, %xmm0, %xmm2
    vsubpd  %xmm1, %xmm0, %xmm3
    vmovupd %xmm2, (%r11)
    vmovupd %xmm3, 16(%r11)
    add     $32, %r11
    cmp     %r15, %r11
    jb      .Ls2

    /* ---- stages len = 4 .. n ---- */
    mov     $4, %r8                 /* len */
    mov     %rdi, %r10
    shr     $2, %r10                /* stride = n/len */
    shl     $4, %r10                /* tstride in bytes = 16*stride */
.Lstage:
    cmp     %rdi, %r8
    ja      .Ldone                  /* len > n -> finished */

    mov     %r8, %r12
    shl     $3, %r12                /* hbytes  = 16*(len/2) = 8*len */
    mov     %r8, %r13
    shl     $4, %r13                /* lenbytes = 16*len */
    mov     %rcx, %r11              /* p = y (block base) */

.Lblock:
    lea     (%r11,%r12), %rbx       /* q = p + hbytes */
    xor     %rax, %rax              /* byte offset within half-block */
    mov     %rsi, %r14              /* twiddle pointer */
.Linner:
    vmovupd (%r11,%rax), %ymm0              /* u  = 2 complexes */
    vmovupd (%rbx,%rax), %ymm1              /* v  = 2 complexes */

    /* gather w = [tw[k], tw[k+stride]] */
    vmovupd (%r14), %xmm2
    vinsertf128 $1, (%r14,%r10), %ymm2, %ymm2

    vmovddup %ymm2, %ymm3                   /* [wr,wr,wr,wr] per lane */
    vshufpd $15, %ymm2, %ymm2, %ymm4        /* [wi,wi,wi,wi] per lane */

    vmulpd  %ymm3, %ymm1, %ymm5             /* [vr*wr, vi*wr] */
    vshufpd $5, %ymm1, %ymm1, %ymm6         /* [vi, vr] */
    vmulpd  %ymm4, %ymm6, %ymm6             /* [vi*wi, vr*wi] */
    vaddsubpd %ymm6, %ymm5, %ymm5           /* v*w */

    vaddpd  %ymm5, %ymm0, %ymm7
    vsubpd  %ymm5, %ymm0, %ymm8
    vmovupd %ymm7, (%r11,%rax)
    vmovupd %ymm8, (%rbx,%rax)

    lea     (%r14,%r10,2), %r14             /* tw += 2*stride */
    add     $32, %rax
    cmp     %r12, %rax
    jb      .Linner

    add     %r13, %r11                      /* next block */
    cmp     %r15, %r11
    jb      .Lblock

    shl     $1, %r8                         /* len *= 2 */
    shr     $1, %r10                        /* stride /= 2 */
    jmp     .Lstage

.Ldone:
    vzeroupper
.Lret:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   fft, .-fft

    .section .note.GNU-stack,"",@progbits
