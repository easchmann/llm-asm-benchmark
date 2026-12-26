    .text
    .globl  trmv
    .type   trmv, @function

/* void trmv(long n, const double *L, const double *x, double *y)
 *   rdi = n
 *   rsi = L
 *   rdx = x
 *   rcx = y
 */
trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8                /* i = 0 */
    movq    %rsi, %r9               /* row pointer = L + i*n */

.Lrow:
    /* length of this row's dot product: m = i + 1 */
    leaq    1(%r8), %r10            /* m */
    xorq    %r11, %r11              /* j = 0 */

    vxorpd  %ymm0, %ymm0, %ymm0     /* acc0 */
    vxorpd  %ymm1, %ymm1, %ymm1     /* acc1 */

    /* ---- 8 doubles per iteration ---- */
    movq    %r10, %rax
    andq    $-8, %rax               /* limit8 = m & ~7 */
    testq   %rax, %rax
    je      .Ltail4

.Lloop8:
    vmovupd (%r9,%r11,8), %ymm2
    vmovupd 32(%r9,%r11,8), %ymm3
    vmovupd (%rdx,%r11,8), %ymm4
    vmovupd 32(%rdx,%r11,8), %ymm5
    vfmadd231pd %ymm2, %ymm4, %ymm0
    vfmadd231pd %ymm3, %ymm5, %ymm1
    addq    $8, %r11
    cmpq    %rax, %r11
    jb      .Lloop8

.Ltail4:
    vaddpd  %ymm1, %ymm0, %ymm0

    /* ---- 4 doubles ---- */
    movq    %r10, %rax
    andq    $-4, %rax               /* limit4 = m & ~3 */
    cmpq    %rax, %r11
    jae     .Lreduce

.Lloop4:
    vmovupd (%r9,%r11,8), %ymm2
    vmovupd (%rdx,%r11,8), %ymm4
    vfmadd231pd %ymm2, %ymm4, %ymm0
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lloop4

.Lreduce:
    /* horizontal sum of ymm0 into xmm0 */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    /* ---- scalar remainder (0..3 elements) ---- */
    cmpq    %r10, %r11
    jae     .Lstore

.Lloop1:
    vmovsd  (%r9,%r11,8), %xmm2
    vmovsd  (%rdx,%r11,8), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm0
    addq    $1, %r11
    cmpq    %r10, %r11
    jb      .Lloop1

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    leaq    (%r9,%rdi,8), %r9       /* row += n */
    addq    $1, %r8
    cmpq    %rdi, %r8
    jb      .Lrow

.Ldone:
    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
