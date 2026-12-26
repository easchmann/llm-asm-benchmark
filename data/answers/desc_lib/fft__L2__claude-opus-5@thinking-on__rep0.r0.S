/* call-id: 023235
 * void fft(long n, const double *tw, const double *x, double *y)
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 * Radix-2 DIT FFT: bit-reversed copy, then log2(n) butterfly stages.
 * tw_m = exp(-2*pi*i*m/n), 0 <= m < n/2.
 */

    .text
    .globl  fft
    .type   fft, @function
    .p2align 4
fft:
    cmpq    $1, %rdi
    jne     .Lgen
/* ---- n == 1: y[0] = x[0] ---- */
    movupd  (%rdx), %xmm0
    movupd  %xmm0, (%rcx)
    ret

.Lgen:
    movq    %rdi, %r11
    shlq    $4, %r11                /* r11 = nb = 16*n  (total bytes)        */

/* ---------- bit-reversed copy  y[rev(i)] = x[i] ---------- */
    xorl    %r8d, %r8d              /* r8 = i  (byte offset into x)          */
    xorl    %r9d, %r9d              /* r9 = rev(i) (byte offset into y)      */
    .p2align 4
.Lbrloop:
    vmovupd (%rdx,%r8), %xmm0
    vmovupd %xmm0, (%rcx,%r9)
    addq    $16, %r8
    cmpq    %r11, %r8
    jae     .Lbrdone
    movq    %r11, %r10
    shrq    $1, %r10                /* mask = nb/2 (top index bit, in bytes) */
.Lbrinc:
    testq   %r10, %r9
    jz      .Lbrset
    xorq    %r10, %r9
    shrq    $1, %r10
    jmp     .Lbrinc
.Lbrset:
    orq     %r10, %r9
    jmp     .Lbrloop
.Lbrdone:

    leaq    (%rcx,%r11), %rdi       /* rdi = y_end = y + nb                  */

/* ---------- stage h = 1 (twiddle == 1) ---------- */
    movq    %rcx, %rax
    .p2align 4
.Lh1:
    vmovupd (%rax), %xmm0           /* u */
    vmovupd 16(%rax), %xmm1         /* v */
    vaddpd  %xmm1, %xmm0, %xmm2
    vsubpd  %xmm1, %xmm0, %xmm3
    vmovupd %xmm2, (%rax)
    vmovupd %xmm3, 16(%rax)
    addq    $32, %rax
    cmpq    %rdi, %rax
    jb      .Lh1

/* ---------- stages h = 2, 4, ..., n/2 ----------
 * r8 = hb  = 16*h          (half-block size in bytes)
 * r9 = tws = 16*n/(2h)     (twiddle stride in bytes)
 */
    movl    $32, %r8d               /* hb for h = 2                          */
    movq    %r11, %r9
    shrq    $2, %r9                 /* tws = nb/4                            */
    .p2align 4
.Lstage:
    cmpq    %r11, %r8               /* while (hb < nb)  i.e.  h < n          */
    jae     .Ldone
    movq    %rcx, %rax              /* rax = current block base pointer      */
    .p2align 4
.Lblock:
    movq    %rsi, %rdx              /* twp = tw                              */
    leaq    (%rax,%r8), %r10        /* limit = block + hb                    */
    .p2align 4
.Linner:
    /* w = [w0r,w0i,w1r,w1i] from tw[j*s] and tw[(j+1)*s] */
    vmovupd (%rdx), %xmm4
    vinsertf128 $1, (%rdx,%r9), %ymm4, %ymm4
    /* v = two complex from upper half-block */
    vmovupd (%rax,%r8), %ymm1
    vmovddup %ymm1, %ymm2                   /* [vr,vr, vr,vr]                */
    vshufpd $15, %ymm1, %ymm1, %ymm3        /* [vi,vi, vi,vi]                */
    vshufpd $5,  %ymm4, %ymm4, %ymm5        /* [wi,wr, wi,wr]                */
    vmulpd  %ymm4, %ymm2, %ymm2             /* [vr*wr, vr*wi, ...]           */
    vmulpd  %ymm5, %ymm3, %ymm3             /* [vi*wi, vi*wr, ...]           */
    vaddsubpd %ymm3, %ymm2, %ymm2           /* t = w*v                       */
    /* u = two complex from lower half-block */
    vmovupd (%rax), %ymm0
    vaddpd  %ymm2, %ymm0, %ymm6
    vsubpd  %ymm2, %ymm0, %ymm7
    vmovupd %ymm6, (%rax)
    vmovupd %ymm7, (%rax,%r8)
    addq    $32, %rax
    leaq    (%rdx,%r9,2), %rdx              /* twp += 2*tws                  */
    cmpq    %r10, %rax
    jb      .Linner

    addq    %r8, %rax                       /* skip upper half-block         */
    cmpq    %rdi, %rax
    jb      .Lblock

    shlq    $1, %r8                         /* h  *= 2                       */
    shrq    $1, %r9                         /* s  /= 2                       */
    jmp     .Lstage

.Ldone:
    vzeroupper
    ret
    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
