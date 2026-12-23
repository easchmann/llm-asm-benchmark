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
    jle     .Ldone

    /* r8 = i (row index) */
    xorq    %r8, %r8
    /* r9 = L + i*n  (row base pointer) */
    movq    %rsi, %r9

.Lrow_loop:
    /* number of elements in this row = i+1, stored in r10 */
    leaq    1(%r8), %r10

    /* accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0      /* acc0 */
    vxorpd  %ymm1, %ymm1, %ymm1      /* acc1 */
    vxorpd  %ymm2, %ymm2, %ymm2      /* acc2 */
    vxorpd  %ymm3, %ymm3, %ymm3      /* acc3 */

    xorq    %r11, %r11               /* j = 0 */

    /* ---- main loop: 16 doubles per iteration ---- */
    movq    %r10, %rax
    andq    $-16, %rax               /* rax = count rounded down to mult of 16 */
    jz      .Ltail8_check

.Lloop16:
    vmovupd   0(%r9,%r11,8), %ymm4
    vmovupd  32(%r9,%r11,8), %ymm5
    vmovupd  64(%r9,%r11,8), %ymm6
    vmovupd  96(%r9,%r11,8), %ymm7

    vmulpd    0(%rdx,%r11,8), %ymm4, %ymm4
    vmulpd   32(%rdx,%r11,8), %ymm5, %ymm5
    vmulpd   64(%rdx,%r11,8), %ymm6, %ymm6
    vmulpd   96(%rdx,%r11,8), %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $16, %r11
    cmpq    %rax, %r11
    jb      .Lloop16

.Ltail8_check:
    /* remaining = r10 - r11 */
    movq    %r10, %rax
    subq    %r11, %rax
    cmpq    $8, %rax
    jb      .Ltail4_check

    vmovupd   0(%r9,%r11,8), %ymm4
    vmovupd  32(%r9,%r11,8), %ymm5
    vmulpd    0(%rdx,%r11,8), %ymm4, %ymm4
    vmulpd   32(%rdx,%r11,8), %ymm5, %ymm5
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $8, %r11

.Ltail4_check:
    movq    %r10, %rax
    subq    %r11, %rax
    cmpq    $4, %rax
    jb      .Lreduce

    vmovupd   0(%r9,%r11,8), %ymm4
    vmulpd    0(%rdx,%r11,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $4, %r11

.Lreduce:
    /* combine the four accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0          /* [a0+a2, a1+a3] */
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0          /* scalar sum in xmm0 */

    /* ---- scalar remainder (0..3 elements) ---- */
    cmpq    %r10, %r11
    jae     .Lstore

.Lscalar:
    vmovsd  (%r9,%r11,8), %xmm1
    vmulsd  (%rdx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    cmpq    %r10, %r11
    jb      .Lscalar

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    /* advance row */
    leaq    (%r9,%rdi,8), %r9
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
