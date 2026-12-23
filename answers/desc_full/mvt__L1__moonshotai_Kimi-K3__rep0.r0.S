    .text
    .globl  mvt
    .type   mvt, @function

/* void mvt(long n, double *x1, double *x2,
            const double *y_1, const double *y_2, const double *A)
   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A          */

mvt:
    movq    %rdi, %r11
    andq    $-4, %r11               /* r11 = n rounded down to multiple of 4 */
    xorq    %r10, %r10              /* r10 = row index i = 0 */

.Lrow_loop:
    cmpq    %rdi, %r10
    jae     .Ldone

    vbroadcastsd (%r8, %r10, 8), %ymm4   /* ymm4 = y_2[i] (all 4 lanes) */
    vxorpd  %ymm3, %ymm3, %ymm3          /* ymm3 = vector dot accumulator */
    vxorpd  %xmm5, %xmm5, %xmm5          /* xmm5 = scalar tail accumulator */
    xorq    %rax, %rax                   /* rax = column index j = 0 */

    /* main loop: 4 columns at a time.
       dot += A[i][j..j+3] * y_1[j..j+3]
       x2[j..j+3] += A[i][j..j+3] * y_2[i]                              */
.Lvec_loop:
    cmpq    %r11, %rax
    jae     .Ltail_loop
    vmovupd (%r9, %rax, 8), %ymm0        /* A[i][j..j+3] */
    vmovupd (%rcx, %rax, 8), %ymm1       /* y_1[j..j+3] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm3
    vmovupd (%rdx, %rax, 8), %ymm2       /* x2[j..j+3] */
    vmulpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx, %rax, 8)
    addq    $4, %rax
    jmp     .Lvec_loop

    /* scalar tail for remaining columns */
.Ltail_loop:
    cmpq    %rdi, %rax
    jae     .Lfinish_row
    vmovsd  (%r9, %rax, 8), %xmm0        /* A[i][j] */
    vmovsd  (%rcx, %rax, 8), %xmm1       /* y_1[j] */
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5
    vmovsd  (%rdx, %rax, 8), %xmm2       /* x2[j] */
    vmulsd  %xmm4, %xmm0, %xmm0          /* xmm4 low = y_2[i] */
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx, %rax, 8)
    addq    $1, %rax
    jmp     .Ltail_loop

    /* reduce dot product and add into x1[i] */
.Lfinish_row:
    vextractf128 $1, %ymm3, %xmm1
    vaddpd  %xmm1, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3          /* xmm3[0] = sum of 4 lanes */
    vaddsd  %xmm5, %xmm3, %xmm3          /* add scalar tail */
    vmovsd  (%rsi, %r10, 8), %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi, %r10, 8)

    addq    $1, %r10
    leaq    (%r9, %rdi, 8), %r9          /* advance to next row of A */
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
