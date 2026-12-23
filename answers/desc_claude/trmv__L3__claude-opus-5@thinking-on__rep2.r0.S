/* trmv: y = L * x, L lower triangular (n x n, row-major)
 * void trmv(long n, const double *L, const double *x, double *y)
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
 *
 * x86-64 System V, AVX/AVX2 (no FMA, no AVX-512).
 */

    .text
    .globl  trmv
    .type   trmv,@function
trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8,  %r8               /* i = 0                    */
    movq    %rsi, %r9               /* row pointer = L + i*n    */

.Lrow:
    leaq    1(%r8), %r10            /* m = i + 1 (row length)   */

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %r11, %r11              /* j = 0                    */

    movq    %r10, %rax
    subq    $16, %rax               /* rax = m - 16 (may wrap)  */
    jb      .Lreduce                /* m < 16 -> skip main loop */

.L16:
    vmovupd   (%r9,%r11,8), %ymm4
    vmulpd    (%rdx,%r11,8), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0

    vmovupd 32(%r9,%r11,8), %ymm5
    vmulpd  32(%rdx,%r11,8), %ymm5, %ymm5
    vaddpd    %ymm5, %ymm1, %ymm1

    vmovupd 64(%r9,%r11,8), %ymm6
    vmulpd  64(%rdx,%r11,8), %ymm6, %ymm6
    vaddpd    %ymm6, %ymm2, %ymm2

    vmovupd 96(%r9,%r11,8), %ymm7
    vmulpd  96(%rdx,%r11,8), %ymm7, %ymm7
    vaddpd    %ymm7, %ymm3, %ymm3

    addq    $16, %r11
    cmpq    %rax, %r11
    jbe     .L16

.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    movq    %r10, %rax
    subq    %r11, %rax              /* rem = m - j              */

    cmpq    $4, %rax
    jb      .Lhsum
.L4:
    vmovupd (%r9,%r11,8), %ymm4
    vmulpd  (%rdx,%r11,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %r11
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .L4

.Lhsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %rax, %rax
    je      .Lstore
.Ls1:
    vmovsd  (%r9,%r11,8), %xmm1
    vmulsd  (%rdx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r11
    subq    $1, %rax
    jne     .Ls1

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    addq    $1, %r8
    leaq    (%r9,%rdi,8), %r9       /* advance one row          */
    cmpq    %rdi, %r8
    jl      .Lrow

.Ldone:
    vzeroupper
    ret
    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
