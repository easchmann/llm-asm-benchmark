/* call-id: 575313 */
/* void fft(long n, const double *tw, const double *x, double *y)
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * Iterative radix-2 DIT FFT:
 *   1) copy x -> y in bit-reversed order
 *   2) for h = 1,2,4,...,n/2:
 *        for each block of 2h elements:
 *          for j = 0..h-1:
 *            t = tw[j*(n/(2h))] * b[j]
 *            a[j], b[j] = a[j] + t, a[j] - t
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

    cmp     $1, %rdi
    jne     .Lmulti

    /* n == 1 : plain copy of one complex number */
    movupd  (%rdx), %xmm0
    movupd  %xmm0, (%rcx)
    jmp     .Lepi

.Lmulti:
    /* ------------------------------------------------------------
     * Phase 1: bit-reversed copy  y[rev(i)] = x[i]
     * r8  = destination byte offset (16 * rev(i))
     * rbx = top bit in byte-offset space = 16 * (n/2) = 8*n
     * r11 = loop counter
     * ------------------------------------------------------------ */
    mov     %rdi, %rbx
    shl     $3, %rbx                /* 8*n */
    xor     %r8d, %r8d
    mov     %rdi, %r11
.Lbr:
    vmovupd (%rdx), %xmm0
    vmovupd %xmm0, (%rcx,%r8)
    add     $16, %rdx
    /* increment r8 as a reversed counter */
    mov     %rbx, %r10
.Lbr_carry:
    test    %r10, %r8
    jz      .Lbr_set
    xor     %r10, %r8
    shr     $1, %r10
    jmp     .Lbr_carry
.Lbr_set:
    add     %r10, %r8
    dec     %r11
    jnz     .Lbr

    /* ------------------------------------------------------------
     * Phase 2: stage h = 1 (all twiddles are 1)
     *   (a,b) -> (a+b, a-b) for every adjacent pair
     * ------------------------------------------------------------ */
    mov     %rcx, %rax
    cmp     $2, %rdi
    jne     .Ls1_vec

    /* n == 2: single butterfly, and this is the only stage */
    movupd  (%rax), %xmm0
    movupd  16(%rax), %xmm1
    movapd  %xmm0, %xmm2
    addpd   %xmm1, %xmm0
    subpd   %xmm1, %xmm2
    movupd  %xmm0, (%rax)
    movupd  %xmm2, 16(%rax)
    jmp     .Lepi

.Ls1_vec:
    mov     %rdi, %r11
    shr     $2, %r11                /* n/4 iterations, two butterflies each */
.Ls1_loop:
    vmovupd (%rax), %ymm0           /* [a0 , b0] */
    vmovupd 32(%rax), %ymm1         /* [a1 , b1] */
    vperm2f128 $0x20, %ymm1, %ymm0, %ymm2   /* [a0 , a1] */
    vperm2f128 $0x31, %ymm1, %ymm0, %ymm3   /* [b0 , b1] */
    vaddpd  %ymm3, %ymm2, %ymm4             /* [a0+b0 , a1+b1] */
    vsubpd  %ymm3, %ymm2, %ymm5             /* [a0-b0 , a1-b1] */
    vperm2f128 $0x20, %ymm5, %ymm4, %ymm0   /* [a0+b0 , a0-b0] */
    vperm2f128 $0x31, %ymm5, %ymm4, %ymm1   /* [a1+b1 , a1-b1] */
    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, 32(%rax)
    add     $64, %rax
    dec     %r11
    jnz     .Ls1_loop

    /* ------------------------------------------------------------
     * Phase 3: stages h = 2, 4, ..., n/2
     * r12 = h
     * r13 = twiddle byte stride = 16 * (n/(2h)) = 8n/h
     * rbp = number of blocks = n/(2h)
     * r14 = 16*h  (half-block size in bytes)
     * ------------------------------------------------------------ */
    mov     $2, %r12
    mov     %rdi, %r13
    shl     $2, %r13                /* 4*n  == 8n/h for h == 2 */
    mov     %rdi, %rbp
    shr     $2, %rbp                /* n/4  == n/(2h) for h == 2 */

.Lstage:
    mov     %r12, %r14
    shl     $4, %r14                /* 16*h */
    mov     %rcx, %r8               /* block base pointer */
    mov     %rbp, %r15              /* block counter */

.Lblock:
    mov     %r8, %rax               /* -> a[0] */
    lea     (%r8,%r14), %rbx        /* -> b[0] */
    mov     %rsi, %r9               /* -> tw[0] */
    mov     %r12, %r10
    shr     $1, %r10                /* h/2 vector iterations */

.Lj:
    /* gather two twiddles: tw[j*step], tw[(j+1)*step] */
    vmovupd (%r9), %xmm4
    vinsertf128 $1, (%r9,%r13), %ymm4, %ymm4    /* [wr0,wi0,wr1,wi1] */
    vmovddup %ymm4, %ymm5                       /* [wr0,wr0,wr1,wr1] */
    vunpckhpd %ymm4, %ymm4, %ymm6               /* [wi0,wi0,wi1,wi1] */

    vmovupd (%rbx), %ymm1                       /* b = [br0,bi0,br1,bi1] */
    vshufpd $0x5, %ymm1, %ymm1, %ymm2           /* [bi0,br0,bi1,br1] */
    vmulpd  %ymm1, %ymm5, %ymm1
    vmulpd  %ymm2, %ymm6, %ymm2
    vaddsubpd %ymm2, %ymm1, %ymm1               /* t = w*b */

    vmovupd (%rax), %ymm0                       /* a */
    vaddpd  %ymm1, %ymm0, %ymm3                 /* a + t */
    vsubpd  %ymm1, %ymm0, %ymm7                 /* a - t */
    vmovupd %ymm3, (%rax)
    vmovupd %ymm7, (%rbx)

    add     $32, %rax
    add     $32, %rbx
    lea     (%r9,%r13,2), %r9       /* j += 2 twiddle steps */
    dec     %r10
    jnz     .Lj

    lea     (%r8,%r14,2), %r8       /* next block: += 2h complex */
    dec     %r15
    jnz     .Lblock

    add     %r12, %r12              /* h   *= 2 */
    shr     $1, %rbp                /* blocks /= 2 */
    shr     $1, %r13                /* stride /= 2 */
    cmp     %rdi, %r12
    jb      .Lstage

.Lepi:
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
