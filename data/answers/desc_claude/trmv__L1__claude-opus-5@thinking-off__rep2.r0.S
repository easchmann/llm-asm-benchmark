    .text
    .globl trmv
    .type   trmv, @function

/* void trmv(long n, const double *L, const double *x, double *y)
 *   rdi = n
 *   rsi = L
 *   rdx = x
 *   rcx = y
 */
trmv:
    testq   %rdi, %rdi
    jle     .Ldone                  /* n < 1 shouldn't happen, but be safe */

    xorq    %r8, %r8                /* i = 0 */
    movq    %rsi, %r9               /* row pointer = L + i*n */

.Lrow:
    /* number of elements in this row: m = i + 1 */
    leaq    1(%r8), %r10            /* m */

    vxorpd  %xmm0, %xmm0, %xmm0     /* ymm0 accumulator (low part zeroed too) */
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    xorq    %r11, %r11              /* j = 0 */

    /* ---- main loop: 16 elements per iteration ---- */
    movq    %r10, %rax
    andq    $-16, %rax              /* limit16 = m & ~15 */
    jz      .Lv4_setup

.Lloop16:
    vmovupd 0(%r9,%r11,8),   %ymm4
    vmovupd 32(%r9,%r11,8),  %ymm5
    vmovupd 64(%r9,%r11,8),  %ymm6
    vmovupd 96(%r9,%r11,8),  %ymm7
    vmulpd  0(%rdx,%r11,8),  %ymm4, %ymm4
    vmulpd  32(%rdx,%r11,8), %ymm5, %ymm5
    vmulpd  64(%rdx,%r11,8), %ymm6, %ymm6
    vmulpd  96(%rdx,%r11,8), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %r11
    cmpq    %rax, %r11
    jb      .Lloop16

.Lv4_setup:
    /* fold the four accumulators into ymm0 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    /* ---- 4 elements per iteration ---- */
    movq    %r10, %rax
    andq    $-4, %rax               /* limit4 = m & ~3 */
    cmpq    %rax, %r11
    jae     .Ltail

.Lloop4:
    vmovupd 0(%r9,%r11,8), %ymm4
    vmulpd  0(%rdx,%r11,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lloop4

.Ltail:
    /* horizontal sum of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* remaining 0..3 scalar elements */
    cmpq    %r10, %r11
    jae     .Lstore

.Lloop1:
    vmovsd  0(%r9,%r11,8), %xmm4
    vmulsd  0(%rdx,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %r11
    cmpq    %r10, %r11
    jb      .Lloop1

.Lstore:
    vmovsd  %xmm0, 0(%rcx,%r8,8)

    /* advance to next row */
    leaq    (%r9,%rdi,8), %r9       /* row += n */
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow

.Ldone:
    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
