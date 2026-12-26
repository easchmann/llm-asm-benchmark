/* call-id: 226725 */
/* void fft(long n, const double *tw, const double *x, double *y)
 *
 * Iterative radix-2 Cooley-Tukey FFT.
 *   1. copy x into y applying the bit-reversal permutation
 *   2. log2(n) butterfly stages in place on y
 *
 * Twiddles: for a stage with half-block size h (block length 2h) the
 * butterfly j needs e^(-2*pi*i*j/(2h)) = tw[j * (n/(2h))], and the
 * largest index used is (h-1)*n/(2h) < n/2, so it is always inside the
 * supplied table.
 *
 * System V AMD64:  rdi = n, rsi = tw, rdx = x, rcx = y
 */

    .text
    .globl  fft
    .type   fft, @function

fft:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    cmpq    $1, %rdi
    jne     .Lgeneral

/* ---------- n == 1 : plain copy, no twiddle access ---------- */
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)
    jmp     .Ldone

.Lgeneral:
/* ---------- step 1: bit-reversal permuted copy ---------- */
    xorq    %r9, %r9                /* rev * 16  (byte offset into y)   */
    xorq    %r10, %r10              /* i   * 16  (byte offset into x)   */
    movq    %rdi, %r11
    shlq    $3, %r11                /* top bit mask scaled by 16: n*8   */
    movq    %rdi, %r8
    shlq    $4, %r8                 /* n*16 = end of the copy           */

.Lbrloop:
    movupd  (%rdx,%r10), %xmm0      /* x[i] (re,im)                     */
    movupd  %xmm0, (%rcx,%r9)       /* y[rev]                           */

    movq    %r11, %rax              /* mask = top bit                   */
.Lbrcarry:
    testq   %rax, %r9               /* bit already set -> clear, carry  */
    je      .Lbrset
    xorq    %rax, %r9
    shrq    $1, %rax
    jmp     .Lbrcarry
.Lbrset:
    orq     %rax, %r9               /* set the first clear bit          */

    addq    $16, %r10
    cmpq    %r8, %r10
    jb      .Lbrloop

/* ---------- step 2: butterfly stages ---------- */
    movq    %rdi, %rbp
    shlq    $4, %rbp                /* nb = n*16, total byte size       */
    movq    %rdi, %rax
    shrq    $1, %rax
    movq    %rax, %r13              /* stride = n/2                     */
    movq    $1, %r12                /* h = 1                            */

.Lstage:
    movq    %r12, %r14
    shlq    $4, %r14                /* hb   = h*16                      */
    movq    %r13, %r15
    shlq    $4, %r15                /* sb   = stride*16                 */
    leaq    (%r14,%r14), %r11       /* lenb = 2*h*16                    */

    xorq    %rbx, %rbx              /* byte offset of the current block */

.Lblock:
    xorq    %r8, %r8                /* j*16 inside the block            */
    xorq    %r9, %r9                /* twiddle byte offset j*stride*16  */

    cmpq    $2, %r12
    jb      .Linner1                /* h == 1 -> one butterfly only     */

/* --- two butterflies per iteration (AVX, 256 bit) --- */
    leaq    -16(%r14), %r10         /* limit = hb - 16                  */

.Linner2:
    leaq    (%rcx,%rbx), %rax
    addq    %r8, %rax               /* &y[block + j]                    */

    vmovupd (%rax), %ymm0                   /* a  = ar,ai,ar',ai'       */
    vmovupd (%rax,%r14), %ymm1              /* b  = br,bi,br',bi'       */

    vmovupd (%rsi,%r9), %xmm2               /* tw[j*stride]             */
    leaq    (%r9,%r15), %rbp                /* (rbp reloaded below)     */
    vmovupd (%rsi,%rbp), %xmm3              /* tw[(j+1)*stride]         */
    vinsertf128 $1, %xmm3, %ymm2, %ymm2     /* w  = wr,wi,wr',wi'       */

    vmovddup %ymm2, %ymm4                   /* wr,wr,wr',wr'            */
    vshufpd $0x0f, %ymm2, %ymm2, %ymm5      /* wi,wi,wi',wi'            */
    vshufpd $0x05, %ymm1, %ymm1, %ymm6      /* bi,br,bi',br'            */

    vmulpd  %ymm1, %ymm4, %ymm7             /* wr*br, wr*bi, ...        */
    vmulpd  %ymm6, %ymm5, %ymm8             /* wi*bi, wi*br, ...        */
    vaddsubpd %ymm8, %ymm7, %ymm7           /* t = w*b                  */

    vaddpd  %ymm7, %ymm0, %ymm9             /* a + t                    */
    vsubpd  %ymm7, %ymm0, %ymm10            /* a - t                    */

    vmovupd %ymm9, (%rax)
    vmovupd %ymm10, (%rax,%r14)

    addq    $32, %r8
    addq    %r15, %r9
    addq    %r15, %r9
    cmpq    %r10, %r8
    jb      .Linner2

    movq    %rdi, %rbp
    shlq    $4, %rbp                /* restore nb                       */
    jmp     .Lnextblock

/* --- scalar butterfly (SSE2), used for h == 1 --- */
.Linner1:
    leaq    (%rcx,%rbx), %rax
    addq    %r8, %rax

    movupd  (%rax), %xmm0           /* a                                */
    movupd  (%rax,%r14), %xmm1      /* b                                */
    movupd  (%rsi,%r9), %xmm2       /* w                                */

    movddup %xmm2, %xmm4            /* wr,wr                            */
    movapd  %xmm2, %xmm5
    unpckhpd %xmm5, %xmm5           /* wi,wi                            */
    movapd  %xmm1, %xmm6
    shufpd  $0x01, %xmm6, %xmm6     /* bi,br                            */

    mulpd   %xmm1, %xmm4            /* wr*br, wr*bi                     */
    mulpd   %xmm6, %xmm5            /* wi*bi, wi*br                     */
    addsubpd %xmm5, %xmm4           /* t = w*b                          */

    movapd  %xmm0, %xmm7
    addpd   %xmm4, %xmm7            /* a + t                            */
    subpd   %xmm4, %xmm0            /* a - t                            */

    movupd  %xmm7, (%rax)
    movupd  %xmm0, (%rax,%r14)

    addq    $16, %r8
    addq    %r15, %r9
    cmpq    %r14, %r8
    jb      .Linner1

.Lnextblock:
    addq    %r11, %rbx
    cmpq    %rbp, %rbx
    jb      .Lblock

    shlq    $1, %r12                /* h *= 2                           */
    shrq    $1, %r13                /* stride /= 2                      */
    movq    %rdi, %rax
    shrq    $1, %rax
    cmpq    %rax, %r12
    jbe     .Lstage

    vzeroupper

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
