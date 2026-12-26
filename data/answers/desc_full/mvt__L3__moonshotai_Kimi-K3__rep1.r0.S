    .text
    .p2align 4
    .globl  mvt
    .type   mvt, @function

/* void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 */
mvt:
    pushq   %r12
    pushq   %r13

    movq    %rdi, %r12              /* n rounded down to a multiple of 16 */
    andq    $-16, %r12
    movq    %rdi, %r13              /* n rounded down to a multiple of 4 */
    andq    $-4, %r13

    xorl    %r10d, %r10d            /* i = 0 */
    movq    %r9, %r11               /* current row of A */

    testq   %rdi, %rdi
    jle     .Lmvt_return

.Lmvt_row:
    vbroadcastsd (%r8,%r10,8), %ymm7    /* y_2[i] */
    vxorps  %ymm0, %ymm0, %ymm0         /* dot-product accumulators */
    vxorps  %ymm1, %ymm1, %ymm1
    vxorps  %ymm2, %ymm2, %ymm2
    vxorps  %ymm3, %ymm3, %ymm3
    xorl    %eax, %eax                  /* j = 0 */

.Lmvt_j16:
    cmpq    %r12, %rax
    jae     .Lmvt_j16_done

    vmovupd 0(%r11,%rax,8), %ymm8       /* A[i][j+0..3] */
    vmovupd 32(%r11,%rax,8), %ymm9      /* A[i][j+4..7] */
    vmovupd 64(%r11,%rax,8), %ymm10     /* A[i][j+8..11] */
    vmovupd 96(%r11,%rax,8), %ymm11     /* A[i][j+12..15] */

    /* x1[i] += dot(A[i][*], y_1[*]) */
    vmulpd  0(%rcx,%rax,8), %ymm8, %ymm12
    vaddpd  %ymm12, %ymm0, %ymm0
    vmulpd  32(%rcx,%rax,8), %ymm9, %ymm13
    vaddpd  %ymm13, %ymm1, %ymm1
    vmulpd  64(%rcx,%rax,8), %ymm10, %ymm14
    vaddpd  %ymm14, %ymm2, %ymm2
    vmulpd  96(%rcx,%rax,8), %ymm11, %ymm15
    vaddpd  %ymm15, %ymm3, %ymm3

    /* x2[j+0..15] += A[i][j+0..15] * y_2[i] */
    vmovupd 0(%rdx,%rax,8), %ymm12
    vmulpd  %ymm7, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm12, %ymm12
    vmovupd %ymm12, 0(%rdx,%rax,8)

    vmovupd 32(%rdx,%rax,8), %ymm13
    vmulpd  %ymm7, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm13, %ymm13
    vmovupd %ymm13, 32(%rdx,%rax,8)

    vmovupd 64(%rdx,%rax,8), %ymm14
    vmulpd  %ymm7, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm14, %ymm14
    vmovupd %ymm14, 64(%rdx,%rax,8)

    vmovupd 96(%rdx,%rax,8), %ymm15
    vmulpd  %ymm7, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm15, %ymm15
    vmovupd %ymm15, 96(%rdx,%rax,8)

    addq    $16, %rax
    jmp     .Lmvt_j16

.Lmvt_j16_done:
.Lmvt_j4:
    cmpq    %r13, %rax
    jae     .Lmvt_j4_done

    vmovupd 0(%r11,%rax,8), %ymm8

    vmulpd  0(%rcx,%rax,8), %ymm8, %ymm12
    vaddpd  %ymm12, %ymm0, %ymm0

    vmovupd 0(%rdx,%rax,8), %ymm13
    vmulpd  %ymm7, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm13, %ymm13
    vmovupd %ymm13, 0(%rdx,%rax,8)

    addq    $4, %rax
    jmp     .Lmvt_j4

.Lmvt_j4_done:
    /* Reduce the four vector accumulators to one scalar. */
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  (%r8,%r10,8), %xmm6         /* scalar y_2[i] */

.Lmvt_tail:
    cmpq    %rdi, %rax
    jae     .Lmvt_tail_done

    vmovsd  0(%r11,%rax,8), %xmm8       /* A[i][j] */

    vmulsd  0(%rcx,%rax,8), %xmm8, %xmm9
    vaddsd  %xmm9, %xmm0, %xmm0         /* x1 dot product */

    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  0(%rdx,%rax,8), %xmm8, %xmm8
    vmovsd  %xmm8, 0(%rdx,%rax,8)       /* x2[j] += A[i][j] * y_2[i] */

    addq    $1, %rax
    jmp     .Lmvt_tail

.Lmvt_tail_done:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0 /* add initial x1[i] */
    vmovsd  %xmm0, (%rsi,%r10,8)

    addq    $1, %r10
    leaq    0(%r11,%rdi,8), %r11        /* advance to next row of A */
    cmpq    %rdi, %r10
    jb      .Lmvt_row

.Lmvt_return:
    vzeroupper
    popq    %r13
    popq    %r12
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
