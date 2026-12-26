.section .text
.globl nrm2
.type nrm2, @function
.align 16
nrm2:
    .cfi_startproc
    /* rdi = n, rsi = x */
    mov     %rdi, %r8                 /* save n */

    /* Zero four YMM accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Main vector loop: process 16 doubles (4 YMM loads) per iteration */
    mov     %rdi, %rcx
    shr     $4, %rcx                  /* n / 16 */
    test    %rcx, %rcx
    jz      .L_reduce

    .p2align 4
.L_vec_loop:
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    add     $128, %rsi                /* advance pointer by 16 doubles */
    dec     %rcx
    jnz     .L_vec_loop

.L_reduce:
    /* Reduce the four YMM accumulators to a single XMM register */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1     /* high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0       /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0       /* horizontal add: xmm0[0] = sum */

    /* Process remaining elements (n % 16) with scalar code */
    mov     %r8, %rcx
    and     $15, %rcx                 /* remainder count */
    test    %rcx, %rcx
    jz      .L_sqrt

    vxorpd  %xmm1, %xmm1, %xmm1       /* scalar accumulator */
.L_scalar_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    add     $8, %rsi
    dec     %rcx
    jnz     .L_scalar_loop

    vaddsd  %xmm1, %xmm0, %xmm0       /* add scalar remainder */

.L_sqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0       /* sqrt of sum */
    ret
    .cfi_endproc
.size nrm2, .-nrm2
