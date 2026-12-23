/* call-id: 301270 */
/*
    void fft(long n, const double *tw, const double *x, double *y)

    Radix-2 DIT FFT.  y_k = sum_j x_j * exp(-2*pi*i*j*k/n).

    System V AMD64: rdi = n, rsi = tw, rdx = x, rcx = y.
    Registers used:
      r11 = n, r8 = tw, r10 = y
      bit-reversal: r9 = byte offset of bit-reversed index, rcx = 8n (MSB mask)
      stage m: r12 = m, r13 = 16m, r14 = 8m, r15 = T = n/m, rcx = 16n
      loops:   rbx = twiddle ptr, rbp = "a" ptr, rdi = "b" ptr,
               rdx = twiddle-pair count, rsi = inner count, rax scratch
    rbx/rbp/r12-r15 are callee-saved and restored before return.
*/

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

    movq    %rdi, %r11              /* r11 = n */
    movq    %rsi, %r8               /* r8  = tw */
    movq    %rcx, %r10              /* r10 = y */

    /* ---------- bit-reversal permutation: y[rev(j)] = x[j] ---------- */
    movq    %r11, %rcx
    shlq    $3, %rcx                /* rcx = 8n : top bit of rev counter *16 */
    xorl    %r9d, %r9d              /* r9  = rev counter * 16 (byte offset) */
.Lperm:
    movupd  (%rdx), %xmm0
    movupd  %xmm0, (%r10,%r9,1)     /* y[rev(j)] = x[j] */
    addq    $16, %rdx
    /* mirrored-counter increment: while (r & k) { r ^= k; k >>= 1; } r |= k */
    movq    %rcx, %rax
.Lrev:
    testq   %rax, %rax
    je      .Lrevdone
    testq   %r9, %rax
    jz      .Lrevset
    xorq    %rax, %r9
    shrq    $1, %rax
    jmp     .Lrev
.Lrevset:
    orq     %rax, %r9
.Lrevdone:
    decq    %rdi
    jnz     .Lperm

    /* ---------- stage s = 2 (twiddles are 1): (c0,c1),(c2,c3) pairs --- */
    cmpq    $1, %r11
    jbe     .Lfft_done
    movq    %r10, %rbp              /* rbp walks through y, 4 complexes/iter */
    movq    %r11, %rsi
    shrq    $2, %rsi                /* n/4 iterations; n == 2 -> 0 */
    jz      .Ls1tail
.Ls1:
    /* A = [c0, c2], B = [c1, c3] (strided so lanes pair adjacent complexes) */
    vmovupd    (%rbp), %xmm0        /* c0 */
    vmovupd    32(%rbp), %xmm1      /* c2 */
    vinsertf128 $1, %xmm1, %ymm0, %ymm0
    vmovupd    16(%rbp), %xmm2      /* c1 */
    vmovupd    48(%rbp), %xmm3      /* c3 */
    vinsertf128 $1, %xmm3, %ymm2, %ymm2
    vaddpd     %ymm0, %ymm2, %ymm4  /* E = [c0+c1, c2+c3] */
    vsubpd     %ymm2, %ymm0, %ymm5  /* O = [c0-c1, c2-c3] */
    /* scatter the pair results back to their own complexes:
       E0 -> complex0, O0 -> complex1, E1 -> complex2, O1 -> complex3 */
    vmovupd    %xmm4, (%rbp)        /* c0 + c1 -> complex 0 */
    vmovupd    %xmm5, 16(%rbp)      /* c0 - c1 -> complex 1 */
    vextractf128 $1, %ymm4, %xmm6
    vextractf128 $1, %ymm5, %xmm7
    vmovupd    %xmm6, 32(%rbp)      /* c2 + c3 -> complex 2 */
    vmovupd    %xmm7, 48(%rbp)      /* c2 - c3 -> complex 3 */
    addq    $64, %rbp
    decq    %rsi
    jnz     .Ls1
.Ls1tail:
    testq   $2, %r11                /* n == 2: one single butterfly left */
    jz      .Ls1done
    vmovupd (%rbp), %xmm0           /* c0 */
    vmovupd 16(%rbp), %xmm1         /* c1 */
    vaddpd  %xmm1, %xmm0, %xmm2     /* c0 + c1 */
    vsubpd  %xmm1, %xmm0, %xmm3     /* c0 - c1 */
    vmovupd %xmm2, (%rbp)
    vmovupd %xmm3, 16(%rbp)
.Ls1done:

    /* ---------- general stages s = m = 4 .. n ---------- */
    movq    %r11, %rcx
    shlq    $4, %rcx                /* rcx = 16n (used to realign rbp) */
    movq    %r11, %r15
    shrq    $2, %r15                /* r15 = T = n/m for m = 4 */
    movq    $4, %r12                /* r12 = m */
    cmpq    %r12, %r11
    jb      .Lfft_done
.Lstage:
    movq    %r12, %r13
    shlq    $4, %r13                /* r13 = 16m : a-ptr step (bytes) */
    movq    %r12, %r14
    shlq    $3, %r14                /* r14 = 8m  : a -> b offset (m/2 complexes) */
    movq    %r15, %r9
    shlq    $4, %r9                 /* r9  = 16T : byte dist between tw[j*T], tw[(j+1)*T] */
    movq    %r12, %rdx
    shrq    $2, %rdx                /* rdx = m/4 : butterfly pairs */
    movq    %r10, %rbp              /* rbp = a pointer for p = 0 */
    movq    %r8, %rbx               /* rbx = twiddle pair pointer */
.Lp:
    vmovupd (%rbx), %xmm0           /* tw[2p*T]     -> w0 */
    leaq    (%rbx,%r9,1), %rax
    vmovupd (%rax), %xmm1           /* tw[(2p+1)*T] -> w1 */
    vinsertf128 $1, %xmm1, %ymm0, %ymm2   /* ymm2 = [w0r w0i w1r w1i] */
    vpermilpd $5, %ymm2, %ymm1      /* ymm1 = [w0i w0r w1i w1r] */
    leaq    (%rbp,%r14,1), %rdi     /* rdi = b pointer = pa + 8m */
    movq    %r15, %rsi              /* rsi = T inner iterations */
.Lk:
    vmovupd (%rbp), %ymm3           /* a = [a0r a0i a1r a1i] */
    vmovupd (%rdi), %ymm4           /* b = [b0r b0i b1r b1i] */
    vmulpd  %ymm4, %ymm2, %ymm5     /* m1 = [w0r*b0r w0i*b0i w1r*b1r w1i*b1i] */
    vmulpd  %ymm4, %ymm1, %ymm6     /* m2 = [w0i*b0r w0r*b0i w1i*b1r w1r*b1i] */
    vpermilpd $5, %ymm5, %ymm7
    vsubpd  %ymm7, %ymm5, %ymm5     /* [Re0 -Re0 Re1 -Re1] */
    vpermilpd $5, %ymm6, %ymm8
    vaddpd  %ymm8, %ymm6, %ymm6     /* [Im0  Im0  Im1  Im1] */
    vblendpd $0xA, %ymm6, %ymm5, %ymm0    /* t = w*b, two complex products */
    vaddpd  %ymm0, %ymm3, %ymm4     /* a + t  -> y[k+j]      */
    vsubpd  %ymm0, %ymm3, %ymm3     /* a - t  -> y[k+j+m/2]  */
    vmovupd %ymm4, (%rbp)
    vmovupd %ymm3, (%rdi)
    addq    %r13, %rbp
    addq    %r13, %rdi
    decq    %rsi
    jnz     .Lk
    leaq    (%rbx,%r9,2), %rbx      /* next twiddle pair: += 32T bytes */
    subq    %rcx, %rbp              /* undo 16m*T = 16n of rbp advance */
    addq    $32, %rbp               /* realign: rbp = y + 32*(p+1) */
    decq    %rdx
    jnz     .Lp
    addq    %r12, %r12              /* m *= 2 */
    shrq    $1, %r15                /* T /= 2 */
    cmpq    %r11, %r12
    jbe     .Lstage
.Lfft_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   fft, .-fft
