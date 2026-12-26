    .text
    .globl fft
    .type fft, @function

/* void fft(long n, const double *tw, const double *x, double *y)
   rdi = n, rsi = tw, rdx = x, rcx = y                          */

fft:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ---- compute bits = log2(n) ---- */
    /* n >= 1 and power of two */
    bsf     %rdi, %r8               /* r8 = bits */

    /* ---- bit reversal permutation copy ---- */
    /* for i in 0..n-1: y[2*rev(i)] = x[2*i], y[2*rev(i)+1] = x[2*i+1] */
    /* Use incremental reverse counter: r = rev(i) maintained by
       adding with carry propagating from the top. */
    xor     %r9, %r9                /* i = 0 */
    xor     %r10, %r10              /* r = 0 */
    testq   %rdi, %rdi
    jle     .Lbr_done
.Lbr_loop:
    /* copy complex x[i] -> y[r] */
    movq    %r9, %rax
    shlq    $4, %rax                /* i*16 */
    movupd  (%rdx,%rax), %xmm0
    movq    %r10, %rax
    shlq    $4, %rax
    movupd  %xmm0, (%rcx,%rax)

    incq    %r9
    cmpq    %rdi, %r9
    jge     .Lbr_done

    /* increment reversed counter r:
       mask = n>>1 ; loop: if (r & mask) { r ^= mask; mask >>= 1 } else { r |= mask; break } */
    movq    %rdi, %r11
    shrq    $1, %r11                /* mask = n/2 */
.Lbr_inc:
    testq   %r11, %r10
    je      .Lbr_set
    xorq    %r11, %r10
    shrq    $1, %r11
    jmp     .Lbr_inc
.Lbr_set:
    orq     %r11, %r10
    jmp     .Lbr_loop
.Lbr_done:

    /* n == 1 -> nothing more to do */
    cmpq    $1, %rdi
    jle     .Ldone

    /* ---- butterfly stages ---- */
    /* registers:
         rdi = n
         rsi = tw
         rcx = y
         r12 = len
         r13 = half
         r14 = step  (n/len)
    */
    movq    $2, %r12                /* len = 2 */

.Lstage_loop:
    movq    %r12, %r13
    shrq    $1, %r13                /* half = len/2 */
    movq    %rdi, %r14
    xorq    %rdx, %rdx
    movq    %r14, %rax
    xorq    %rdx, %rdx
    divq    %r12                    /* rax = n/len */
    movq    %rax, %r14              /* step */

    /* twiddle stride in bytes = 16*step */
    movq    %r14, %r15
    shlq    $4, %r15                /* tw byte stride per j */

    /* outer: s = 0 ; s < n ; s += len */
    xor     %rbx, %rbx              /* s = 0 */

.Lblock_loop:
    /* a pointer = y + 16*s ; b pointer = a + 16*half */
    movq    %rbx, %rax
    shlq    $4, %rax
    leaq    (%rcx,%rax), %r8        /* a */
    movq    %r13, %rax
    shlq    $4, %rax
    leaq    (%r8,%rax), %r9         /* b */
    movq    %rsi, %r10              /* tw pointer for j = 0 */
    movq    %r13, %r11              /* j counter = half */

    /* If half >= 2 and step... we handle 2 j's at a time when possible.
       Two consecutive j use twiddles at r10 and r10+r15 which are not
       contiguous in general, so gather them into a ymm. */
    cmpq    $2, %r11
    jb      .Lj_scalar

.Lj_loop2:
    /* load twiddles for j and j+1:
         xmm2 = [wr0, wi0]  xmm3 = [wr1, wi1] */
    movupd  (%r10), %xmm2
    movupd  (%r10,%r15), %xmm3
    vinsertf128 $1, %xmm3, %ymm2, %ymm2     /* ymm2 = [wr0,wi0,wr1,wi1] */

    vunpcklpd %ymm2, %ymm2, %ymm4           /* wr0,wr0,wr1,wr1 */
    vunpckhpd %ymm2, %ymm2, %ymm5           /* wi0,wi0,wi1,wi1 */

    vmovupd (%r9), %ymm6                    /* b: br0,bi0,br1,bi1 */
    vshufpd $0x5, %ymm6, %ymm6, %ymm7       /* bi0,br0,bi1,br1 */

    vmulpd  %ymm4, %ymm6, %ymm8             /* wr*br, wr*bi */
    vmulpd  %ymm5, %ymm7, %ymm9             /* wi*bi, wi*br */
    /* want: tr = wr*br - wi*bi ; ti = wr*bi + wi*br  -> addsub pattern */
    vaddsubpd %ymm9, %ymm8, %ymm10          /* lane0: a0-b0, lane1: a1+b1 */

    vmovupd (%r8), %ymm11                   /* a */
    vsubpd  %ymm10, %ymm11, %ymm12          /* a - t */
    vaddpd  %ymm10, %ymm11, %ymm13          /* a + t */
    vmovupd %ymm12, (%r9)
    vmovupd %ymm13, (%r8)

    addq    $32, %r8
    addq    $32, %r9
    leaq    (%r10,%r15,2), %r10
    subq    $2, %r11
    cmpq    $2, %r11
    jae     .Lj_loop2

.Lj_scalar:
    testq   %r11, %r11
    je      .Lj_done
.Lj_loop1:
    movupd  (%r10), %xmm2                   /* wr, wi */
    movapd  %xmm2, %xmm4
    unpcklpd %xmm4, %xmm4                   /* wr, wr */
    movapd  %xmm2, %xmm5
    unpckhpd %xmm5, %xmm5                   /* wi, wi */

    movupd  (%r9), %xmm6                    /* br, bi */
    movapd  %xmm6, %xmm7
    shufpd  $1, %xmm7, %xmm7                /* bi, br */

    mulpd   %xmm4, %xmm6                    /* wr*br, wr*bi */
    mulpd   %xmm5, %xmm7                    /* wi*bi, wi*br */
    addsubpd %xmm7, %xmm6                   /* wr*br-wi*bi, wr*bi+wi*br */

    movupd  (%r8), %xmm11
    movapd  %xmm11, %xmm12
    subpd   %xmm6, %xmm12
    addpd   %xmm6, %xmm11
    movupd  %xmm12, (%r9)
    movupd  %xmm11, (%r8)

    addq    $16, %r8
    addq    $16, %r9
    addq    %r15, %r10
    decq    %r11
    jne     .Lj_loop1

.Lj_done:
    addq    %r12, %rbx              /* s += len */
    cmpq    %rdi, %rbx
    jb      .Lblock_loop

    shlq    $1, %r12                /* len *= 2 */
    cmpq    %rdi, %r12
    jbe     .Lstage_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
