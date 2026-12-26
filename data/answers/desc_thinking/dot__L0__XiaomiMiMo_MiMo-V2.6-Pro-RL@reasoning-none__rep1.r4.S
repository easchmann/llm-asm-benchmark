    .globl dot
    .text
dot:
    xorl    %eax, %eax
    cvtsi2sd %eax, %xmm0          /* s = 0.0 */
    testq   %rdi, %rdi
    jle     .L_done

    cmpq    $16, %rdi
    jb      .L_scalar

    /* Main loop: 16 elements (4 x 4) per iteration */
    movq    %rdi, %rcx
    shrq    $4, %rcx              /* number of 16-element blocks */

    vpxor   %ymm4, %ymm4, %ymm4   /* acc0 */
    vpxor   %ymm5, %ymm5, %ymm5   /* acc1 */
    vpxor   %ymm6, %ymm6, %ymm6   /* acc2 */
    vpxor   %ymm7, %ymm7, %ymm7   /* acc3 */

.L_loop:
    vmovupd (%rsi), %ymm0
    vmovupd 32(%rsi), %ymm1
    vmovupd 64(%rsi), %ymm2
    vmovupd 96(%rsi), %ymm3

    vmulpd  (%rdx), %ymm0, %ymm0
    vmulpd  32(%rdx), %ymm1, %ymm1
    vmulpd  64(%rdx), %ymm2, %ymm2
    vmulpd  96(%rdx), %ymm3, %ymm3

    vaddpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm1, %ymm5, %ymm5
    vaddpd  %ymm2, %ymm6, %ymm6
    vaddpd  %ymm3, %ymm7, %ymm7

    addq    $128, %rsi
    addq    $128, %rdx
    decq    %rcx
    jnz     .L_loop

    /* Horizontal reduction of the 4 accumulators */
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm4   /* 2 doubles */
    vhaddpd %xmm4, %xmm4, %xmm4   /* 1 double in low element */
    vmovsd  %xmm4, %xmm0, %xmm0   /* scalar s */

    /* Remaining elements (n mod 16) */
    movq    %rdi, %rcx
    andq    $15, %rcx
    jz      .L_finish

.L_tail:
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_tail

.L_finish:
    vzeroupper
    ret

.L_scalar:
    /* n < 16: simple scalar loop (s is still 0.0 in xmm0) */
.L_scalar_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .L_scalar_loop

.L_done:
    vzeroupper
    ret
