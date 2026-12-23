    .text
    .p2align 4
    .globl  mvt
    .type   mvt, @function

/*  void mvt(long n, double *x1, double *x2,
 *           const double *y_1, const double *y_2, const double *A)
 *
 *   rdi = n      rsi = x1     rdx = x2
 *   rcx = y_1    r8  = y_2    r9  = A
 *
 *  r12 -> x2 (saved)          r13 -> y_2 (saved)      r14 -> loop counter
 *  r10 -> n*8 (row stride)    rdi kept = n
 */
mvt:
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdx, %r12              /* r12 = x2                */
    movq    %r8,  %r13              /* r13 = y_2               */
    leaq    (,%rdi,8), %r10         /* r10 = n*8 (row stride)  */

    /* ---------------------------------------------------------------
     *  x1[i] += sum_j A[i*n + j] * y_1[j]      (row wise, contiguous)
     * --------------------------------------------------------------- */
    movq    %rdi, %r14              /* i counter                */
    movq    %r9,  %rax              /* current A row pointer    */

.L1_row:
    vxorpd  %ymm0, %ymm0, %ymm0     /* 4 lane partial sums      */
    vxorpd  %ymm1, %ymm1, %ymm1
    movq    %rax, %rdx              /* a = row base             */
    movq    %rcx, %r11              /* b = y_1                  */
    movq    %rdi, %r8               /* remaining j count        */

    cmpq    $8, %r8
    jb      .L1_do4
.L1_8:                              /* 8 elements per iteration */
    vmovupd (%rdx),   %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd  (%r11),   %ymm2, %ymm2
    vmulpd  32(%r11), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $64, %rdx
    addq    $64, %r11
    subq    $8, %r8
    cmpq    $8, %r8
    jae     .L1_8

.L1_do4:
    testq   %r8, %r8
    jz      .L1_sum
    cmpq    $4, %r8
    jb      .L1_scalar
    vmovupd (%rdx), %ymm2           /* last 4 elements          */
    vmulpd  (%r11), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rdx
    addq    $32, %r11
    subq    $4, %r8

.L1_scalar:
    testq   %r8, %r8
    jz      .L1_sum
    vxorpd  %ymm4, %ymm4, %ymm4     /* holds the scalar tail    */
.L1_sloop:
    vmovsd  (%rdx), %xmm2
    vmulsd  (%r11), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    addq    $8, %rdx
    addq    $8, %r11
    decq    %r8
    jnz     .L1_sloop
    vaddpd  %ymm4, %ymm0, %ymm0     /* lane0 += tail, rest +0   */

.L1_sum:                            /* horizontal reduction     */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm1
    vmovsd  (%rsi), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)

    addq    %r10, %rax              /* next matrix row          */
    addq    $8, %rsi                /* next x1 element          */
    decq    %r14
    jnz     .L1_row

    /* ---------------------------------------------------------------
     *  x2[i] += sum_j A[j*n + i] * y_2[j]
     *  computed as :  for j in rows { for i in block { x2[i] += A[j*n+i]*y_2[j] } }
     *  (same j-order of accumulation as the original code)
     * --------------------------------------------------------------- */
    movq    %rdi, %r14              /* columns left             */
    xorq    %r11, %r11              /* column byte offset       */
    cmpq    $32, %r14
    jb      .L2_quad_head

.L2_32:                             /* 32 columns per block      */
    leaq    (%r12,%r11), %rax
    vmovupd (%rax),      %ymm0
    vmovupd 32(%rax),    %ymm1
    vmovupd 64(%rax),    %ymm2
    vmovupd 96(%rax),    %ymm3
    vmovupd 128(%rax),   %ymm4
    vmovupd 160(%rax),   %ymm5
    vmovupd 192(%rax),   %ymm6
    vmovupd 224(%rax),   %ymm7
    leaq    (%r9,%r11), %rdx        /* A[j*n + i0] pointer      */
    movq    %r13, %rcx              /* y_2 pointer              */
    movq    %rdi, %rsi              /* j counter                */
.L2_32_j:
    vbroadcastsd (%rcx), %ymm8
    vmovupd (%rdx),      %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm0, %ymm0
    vmovupd 32(%rdx),    %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm1, %ymm1
    vmovupd 64(%rdx),    %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm2, %ymm2
    vmovupd 96(%rdx),    %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm3, %ymm3
    vmovupd 128(%rdx),   %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm4, %ymm4
    vmovupd 160(%rdx),   %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm5, %ymm5
    vmovupd 192(%rdx),   %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm6, %ymm6
    vmovupd 224(%rdx),   %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm7, %ymm7
    addq    %r10, %rdx              /* next matrix row          */
    addq    $8, %rcx                /* next y_2 element         */
    decq    %rsi
    jnz     .L2_32_j

    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, 32(%rax)
    vmovupd %ymm2, 64(%rax)
    vmovupd %ymm3, 96(%rax)
    vmovupd %ymm4, 128(%rax)
    vmovupd %ymm5, 160(%rax)
    vmovupd %ymm6, 192(%rax)
    vmovupd %ymm7, 224(%rax)

    addq    $256, %r11
    subq    $32, %r14
    cmpq    $32, %r14
    jae     .L2_32

.L2_quad_head:                      /* 4 columns per block      */
    cmpq    $4, %r14
    jb      .L2_scalar_head
.L2_quad:
    leaq    (%r12,%r11), %rax
    vmovupd (%rax), %ymm0
    leaq    (%r9,%r11), %rdx
    movq    %r13, %rcx
    movq    %rdi, %rsi
.L2_quad_j:
    vbroadcastsd (%rcx), %ymm8
    vmovupd (%rdx), %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm0, %ymm0
    addq    %r10, %rdx
    addq    $8, %rcx
    decq    %rsi
    jnz     .L2_quad_j
    vmovupd %ymm0, (%rax)
    addq    $32, %r11
    subq    $4, %r14
    cmpq    $4, %r14
    jae     .L2_quad

.L2_scalar_head:                    /* 1 column at a time       */
    testq   %r14, %r14
    jz      .L2_done
.L2_scalar:
    leaq    (%r12,%r11), %rax
    vmovsd  (%rax), %xmm0
    leaq    (%r9,%r11), %rdx
    movq    %r13, %rcx
    movq    %rdi, %rsi
.L2_scalar_j:
    vmovsd  (%rdx), %xmm8
    vmulsd  (%rcx), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    addq    %r10, %rdx
    addq    $8, %rcx
    decq    %rsi
    jnz     .L2_scalar_j
    vmovsd  %xmm0, (%rax)
    addq    $8, %r11
    decq    %r14
    jnz     .L2_scalar

.L2_done:
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
