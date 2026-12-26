    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* n */
    leaq    0(,%rdi,8), %r13        /* row stride in bytes: 8*n */
    movq    %r8, %r14               /* x */
    movq    %r9, %r15               /* y */

    movq    %rdi, %r8
    andq    $-4, %r8                /* vector limit: n rounded down to 4 */
    xorl    %r10d, %r10d            /* i = 0 */

.Lgesummv_row:
    vxorpd  %ymm2, %ymm2, %ymm2     /* dot product accumulator for A */
    vxorpd  %ymm3, %ymm3, %ymm3     /* dot product accumulator for B */
    xorl    %r11d, %r11d            /* j = 0 */

    cmpq    %r8, %r11
    jae     .Lgesummv_reduce

    .p2align 4
.Lgesummv_vector:
    vmovupd (%r14,%r11,8), %ymm4    /* x[j..j+3] */

    vmovupd (%rsi,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdx,%r11,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    addq    $4, %r11
    cmpq    %r8, %r11
    jb      .Lgesummv_vector

.Lgesummv_reduce:
    /* Reduce the four A lanes to one scalar in xmm2. */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    /* Reduce the four B lanes to one scalar in xmm3. */
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    cmpq    %r12, %r11
    jae     .Lgesummv_finish_row

    .p2align 4
.Lgesummv_tail:
    vmovsd  (%r14,%r11,8), %xmm4

    vmovsd  (%rsi,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%rdx,%r11,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3

    incq    %r11
    cmpq    %r12, %r11
    jb      .Lgesummv_tail

.Lgesummv_finish_row:
    vmulsd  %xmm2, %xmm0, %xmm4     /* alpha * dotA */
    vmulsd  %xmm3, %xmm1, %xmm5     /* beta * dotB */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15,%r10,8)

    incq    %r10
    addq    %r13, %rsi
    addq    %r13, %rdx
    cmpq    %r12, %r10
    jb      .Lgesummv_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
