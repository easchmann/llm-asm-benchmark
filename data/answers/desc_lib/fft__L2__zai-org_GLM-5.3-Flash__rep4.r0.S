/* call-id: 516388 */
/*
    void fft(long n, const double *tw, const double *x, double *y)

    Radix-2 DIT FFT.  y_k = sum_j x_j * exp(-2*pi*i*j*k/n).

    System V AMD64: rdi = n, rsi = tw, rdx = x, rcx = y.
    Registers used (leaf function, nothing saved):
      r11 = n, r8 = tw, r10 = y
      bit-reversal: r9 = byte offset of bit-reversed index, rcx = 8n (MSB mask)
      stage m: r12 = m, r13 = 16m, r14 = 8m, r15 = T = n/m, rcx = 16n
      loops:   rbx = twiddle ptr, rbp = "a" ptr, rdi = "b" ptr,
               rdx = pairs-of-twiddles count, rsi = inner count, rax scratch
*/

    .text
    .p2align 4
    .globl  fft
    .type   fft, @function
fft:
    movq    %rdi, %r11              /* r11 = n */
    movq    %rsi, %r8               /* r8  = tw */
    movq    %rcx, %r10              /* r10 = y */

    /* ---------- bit-reversal permutation: y[rev(j)] = x[j] ---------- */
    movq    %r11, %rcx
    shlq    $3, %rcx                /* rcx = 8n : MSB of rev counter (x16 bytes) */
    xorl    %r9d, %r9d              /* r9  = rev counter * 16 (byte offset) */
.Lperm:
    movupd  (%rdx), %xmm0
    movupd  %xmm0, (%r10,%r9,1)     /* y[rev(j)] = x[j] */
    addq    $16, %rdx
    /* advance mirrored counter: while (r & k) { r ^= k; k >>= 1; } r |= k */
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

    /* ---------- stage m = 2 (twiddles are 1) ---------- */
    cmpq    $1, %r11
    jbe     .Lfft_done
    movq    %r10, %rbp              /* rbp walks through y */
    movq    %r11, %rsi
    shrq    $2, %rsi                /* n/4 iterations: 2 blocks = 4 complexes */
.Ls1:
    vmovupd (%rbp), %ymm0           /* [u0, u1] */
    vmovupd 32(%rbp), %ymm1         /* [v0, v1] */
    vaddpd  %ymm1, %ymm0, %ymm2
    vsubpd  %ymm1, %ymm0, %ymm3
    vmovupd %ymm2, (%rbp)
    vmovupd %ymm3, 32(%rbp)
    addq    $64, %rbp
    decq    %rsi
    jnz     .Ls1
    testq   $2, %r11                /* n % 4 == 2 : one single block left */
    jz      .Ls1done
    vmovupd (%rbp), %xmm0           /* u */
    vmovupd 16(%rbp), %xmm1         /* v */
    vaddpd  %xmm1, %xmm0, %xmm2
    vsubpd  %xmm1, %xmm0, %xmm3
    vmovupd %xmm2, (%rbp)
    vmovupd %xmm3, 16(%rbp)
.Ls1done:

    /* ---------- general stages m = 4 .. n ---------- */
    movq    %r11, %rcx
    shlq    $4, %rcx                /* rcx = 16n (constant, used to realign rbp) */
    movq    %r11, %r15
    shrq    $2, %r15                /* r15 = T = n/m for m = 4 */
    movq    $4, %r12                /* r12 = m */
    cmpq    %r12, %r11
    jb      .Lfft_done
.Lstage:
    movq    %r12, %r13
    shlq    $4, %r13                /* r13 = 16m : block step (bytes) */
    movq    %r12, %r14
    shlq    $3, %r14                /* r14 = 8m  : a -> b offset (half block) */
    movq    %r15, %r9
    shlq    $4, %r9                 /* r9  = 16T : distance tw[2p*T] to tw[(2p+1)*T] */
    movq    %r12, %rdx
    shrq    $2, %rdx                /* rdx = m/4 : twiddle pairs */
    movq    %r10, %rbp              /* rbp = a pointer for p = 0 */
    movq    %r8, %rbx               /* rbx = twiddle pair pointer */
.Lp:
    vmovupd (%rbx), %xmm0           /* tw[2p*T] */
    leaq    (%rbx,%r9,1), %rax
    vmovupd (%rax), %xmm1           /* tw[(2p+1)*T] */
    vinsertf128 $1, %xmm1, %ymm0, %ymm2   /* ymm2 = [w0, w1] */
    vpermilpd $5, %ymm2, %ymm1      /* ymm1 = [w0i, w0r, w1i, w1r] */
    leaq    (%rbp,%r14,1), %rdi     /* rdi = b pointer = pa + 8m */
    movq    %r15, %rsi              /* rsi = T inner iterations */
.Lk:
    vmovupd (%rbp), %ymm3           /* a = [a0r a0i a1r a1i] */
    vmovupd (%rdi), %ymm4           /* b = [b0r b0i b1r b1i] */
    vmulpd  %ymm4, %ymm2, %ymm5     /* m1 = [w0r*b0r w0i*b0i w1r*b1r w1i*b1i] */
    vmulpd  %ymm4, %ymm1, %ymm6     /* m2 = [w0i*b0r w0r*b0i w1i*b1r w1r*b1i] */
    vpermilpd $5, %ymm5, %ymm7
    vsubpd  %ymm7, %ymm5, %ymm5     /* [t0re -t0re t1re -t1re] */
    vpermilpd $5, %ymm6, %ymm8
    vaddpd  %ymm8, %ymm6, %ymm6     /* [t0im t0im t1im t1im] */
    vblendpd $0xA, %ymm6, %ymm5, %ymm0    /* t = w*b, two complex products */
    vaddpd  %ymm0, %ymm3, %ymm4     /* a + t  -> y[k+j]      */
    vsubpd  %ymm0, %ymm3, %ymm3     /* a - t  -> y[k+j+m/2]  */
    vmovupd %ymm4, (%rbp)
    vmovupd %ymm3, (%rdi)
    addq    %r13, %rbp
    addq    %r13, %rdi
    decq    %rsi
    jnz     .Lk
    leaq    (%rbx,%r9,2), %rbx      /* next twiddle pair: twp += 32*T */
    subq    %rcx, %rbp              /* inner loop advanced rbp by 16m*T = 16n */
    addq    $32, %rbp               /* realign: rbp = y + 32*(p+1) */
    decq    %rdx
    jnz     .Lp
    addq    %r12, %r12              /* m *= 2 */
    shrq    $1, %r15                /* T /= 2 */
    cmpq    %r11, %r12
    jbe     .Lstage
.Lfft_done:
    vzeroupper
    ret
    .size   fft, .-fft
