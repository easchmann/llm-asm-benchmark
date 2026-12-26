/* call-id: 533076 */
/* Iterative radix-2 FFT (decimation in time), x86-64 / AVX, AT&T syntax */

    .text
    .globl fft
    .type   fft, @function
    .align  16
fft:
    /* rdi = n, rsi = tw, rdx = x, rcx = y */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    cmpq    $1, %rdi
    jne     .Lbig

    /* ------- n == 1 : plain copy of one complex ------- */
    movupd  (%rdx), %xmm0
    movupd  %xmm0, (%rcx)
    jmp     .Lret

.Lbig:
    /* ---------------- bit-reversal permutation ---------------- */
    movq    %rdi, %r11
    shlq    $4, %r11            /* r11 = 16*n = byte size of y/x      */
    movq    %rdi, %r8
    shrq    $1, %r8             /* r8  = n/2  (mask seed)             */
    xorq    %rax, %rax          /* rax = 16*i (byte offset into x)    */
    xorq    %rbx, %rbx          /* rbx = r    (reversed index)        */

.Lbr:
    movupd  (%rdx,%rax), %xmm0  /* x[2i], x[2i+1]                     */
    movq    %rbx, %r9
    shlq    $4, %r9
    movupd  %xmm0, (%rcx,%r9)   /* y[2r], y[2r+1]                     */
    addq    $16, %rax
    cmpq    %r11, %rax
    jae     .Lbrdone
    /* incremental reversed increment of r */
    movq    %r8, %r9            /* m = n/2 */
.Lbru:
    testq   %r9, %rbx
    jz      .Lbrset
    xorq    %r9, %rbx
    shrq    $1, %r9
    jmp     .Lbru
.Lbrset:
    orq     %r9, %rbx
    jmp     .Lbr
.Lbrdone:

    /* ---------------- pass len = 2 (half = 1) ----------------- */
    vmovupd (%rsi), %xmm1               /* w = (wr, wi) = tw[0],tw[1] */
    vmovddup %xmm1, %xmm2               /* [wr, wr]                   */
    vunpckhpd %xmm1, %xmm1, %xmm3       /* [wi, wi]                   */
    movq    %rcx, %rax
    leaq    (%rcx,%r11), %r9            /* end of y                   */
.Lp2:
    vmovupd (%rax), %xmm6               /* a = [a0, a1]               */
    vmovupd 16(%rax), %xmm0             /* b = [b0, b1]               */
    vmulpd  %xmm0, %xmm2, %xmm4         /* [wr*b0, wr*b1]             */
    vshufpd $1, %xmm0, %xmm0, %xmm5     /* [b1, b0]                   */
    vmulpd  %xmm5, %xmm3, %xmm5         /* [wi*b1, wi*b0]             */
    vaddsubpd %xmm5, %xmm4, %xmm4       /* [tr, ti]                   */
    vsubpd  %xmm4, %xmm6, %xmm7         /* a - t                      */
    vaddpd  %xmm4, %xmm6, %xmm6         /* a + t                      */
    vmovupd %xmm6, (%rax)
    vmovupd %xmm7, 16(%rax)
    addq    $32, %rax
    cmpq    %r9, %rax
    jb      .Lp2

    cmpq    $2, %rdi
    je      .Lret

    /* ------------- passes len = 4, 8, ... , n ------------------ */
    movq    $64, %r13                   /* lenb  = 16*len  (len = 4)  */
    movq    $32, %r14                   /* halfb = 16*half            */
    movq    %rdi, %r12
    shlq    $2, %r12                    /* twstride = 16*(n/len)=4*n  */

.Louter:
    movq    %rcx, %r15                  /* base of current block      */
.Lsloop:
    movq    %r15, %rax                  /* a pointer                  */
    leaq    (%r15,%r14), %rbx           /* b pointer = a + 16*half    */
    movq    %rsi, %rbp                  /* twiddle pointer            */
    movq    %r14, %r8                   /* bytes of half remaining    */

.Ljvec:
    /* load w[j] and w[j+1] into one ymm: [wr0,wi0,wr1,wi1] */
    vmovupd (%rbp), %xmm1
    vinsertf128 $1, (%rbp,%r12), %ymm1, %ymm1
    vmovupd (%rbx), %ymm0               /* b: [b0,b1,b2,b3]           */
    vmovddup %ymm1, %ymm2               /* [wr0,wr0,wr1,wr1]          */
    vunpckhpd %ymm1, %ymm1, %ymm3       /* [wi0,wi0,wi1,wi1]          */
    vmulpd  %ymm0, %ymm2, %ymm4         /* wr*[b0,b1,b2,b3]           */
    vshufpd $5, %ymm0, %ymm0, %ymm5     /* [b1,b0,b3,b2]              */
    vmulpd  %ymm5, %ymm3, %ymm5         /* wi*[b1,b0,b3,b2]           */
    vaddsubpd %ymm5, %ymm4, %ymm4       /* [tr0,ti0,tr1,ti1]          */
    vmovupd (%rax), %ymm6               /* a                          */
    vsubpd  %ymm4, %ymm6, %ymm7         /* a - t                      */
    vaddpd  %ymm4, %ymm6, %ymm6         /* a + t                      */
    vmovupd %ymm6, (%rax)
    vmovupd %ymm7, (%rbx)
    addq    $32, %rax
    addq    $32, %rbx
    leaq    (%rbp,%r12,2), %rbp         /* w += 2*twstride            */
    subq    $32, %r8
    jnz     .Ljvec

    addq    %r13, %r15                  /* next block: s += len       */
    movq    %r15, %rdx
    subq    %rcx, %rdx
    cmpq    %r11, %rdx
    jb      .Lsloop

    shlq    $1, %r13                    /* len  *= 2                  */
    shlq    $1, %r14                    /* half *= 2                  */
    shrq    $1, %r12                    /* step /= 2                  */
    cmpq    %r11, %r13
    jbe     .Louter

.Lret:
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
