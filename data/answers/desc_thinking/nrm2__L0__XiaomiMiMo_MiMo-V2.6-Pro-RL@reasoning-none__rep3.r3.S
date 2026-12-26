    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n (long), rsi = x (const double *)

    vpxor   %ymm0, %ymm0, %ymm0

    mov     %rdi, %rcx
    shr     $2, %rcx
    jz      .L_scalar

.L_vec_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    dec     %rcx
    jnz     .L_vec_loop

.L_scalar:
    mov     %rdi, %rcx
    and     $3, %rcx
    jz      .L_reduce

.L_sca_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    dec     %rcx
    jnz     .L_sca_loop

.L_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0          # xmm0[0] = L0+L2, xmm0[1] = L1+L3
    vunpckhpd %xmm0, %xmm0, %xmm2        # xmm2[0] = xmm0[1] = L1+L3
    vaddsd  %xmm2, %xmm0, %xmm0          # xmm0[0] = L0+L1+L2+L3 + L0+L2

    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret
    .size nrm2, .-nrm2
