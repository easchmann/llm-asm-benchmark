    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n (long), rsi = x (const double *)

    vpxor   %ymm0, %ymm0, %ymm0          # zero accumulator (4 doubles)

    mov     %rdi, %rcx
    shr     $2, %rcx                      # rcx = n / 4
    jz      .L_scalar

.L_vec_loop:
    vmovupd (%rsi), %ymm1                 # load x[i..i+3]
    vmulpd  %ymm1, %ymm1, %ymm1          # square
    vaddpd  %ymm1, %ymm0, %ymm0          # accumulate
    addq    $32, %rsi                     # advance pointer by 4 doubles
    dec     %rcx
    jnz     .L_vec_loop

.L_scalar:
    mov     %rdi, %rcx
    and     $3, %rcx                      # rcx = n % 4
    jz      .L_reduce

.L_sca_loop:
    vmovsd  (%rsi), %xmm1                 # load next double
    vmulsd  %xmm1, %xmm1, %xmm1          # square
    vaddsd  %xmm1, %xmm0, %xmm0          # accumulate low lane
    addq    $8, %rsi
    dec     %rcx
    jnz     .L_sca_loop

.L_reduce:
    # Reduce 4 doubles in ymm0 to a single sum in xmm0[0]
    vextractf128 $1, %ymm0, %xmm1        # xmm1 = high 128 bits (lanes 2,3)
    vaddpd  %xmm1, %xmm0, %xmm0          # xmm0[0] = l0 + l2, xmm0[1] = l1 + l3
    vunpckhpd %xmm0, %xmm0, %xmm1        # xmm1[0] = xmm0[1]
    vaddsd  %xmm1, %xmm0, %xmm0          # xmm0[0] = total sum

    vsqrtsd %xmm0, %xmm0, %xmm0          # xmm0 = sqrt(sum)

    vzeroupper
    ret
    .size nrm2, .-nrm2
