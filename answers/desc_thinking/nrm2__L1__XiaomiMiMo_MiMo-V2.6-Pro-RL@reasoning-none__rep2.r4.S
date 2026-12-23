    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n (>= 1), rsi = x ; return sqrt(sum x[i]^2) in xmm0

    vxorpd  %ymm2, %ymm2, %ymm2          # lo accumulator
    vxorpd  %ymm3, %ymm3, %ymm3          # hi accumulator

    movq    %rdi, %rdx
    shrq    $3, %rdx                      # blocks = n / 8
    andq    $7, %rdi                      # tail = n % 8

    testq   %rdx, %rdx
    jz      .L_tail

.L_loop8:
    vmovupd   (%rsi), %ymm0
    vmovupd 32(%rsi), %ymm1
    vmulpd    %ymm0, %ymm0, %ymm0
    vmulpd    %ymm1, %ymm1, %ymm1
    vaddpd    %ymm0, %ymm2, %ymm2
    vaddpd    %ymm1, %ymm3, %ymm3
    addq      $64, %rsi
    decq      %rdx
    jnz       .L_loop8

.L_tail:
    testq   %rdi, %rdi
    je      .L_reduce

.L_tail_loop:
    vmovsd  (%rsi), %xmm0
    addq    $8, %rsi
    vmulsd  %xmm0, %xmm0, %xmm0
    vaddsd  %ymm0, %ymm2, %ymm2          # 256-bit add: adds low double only
    decq    %rdi
    jnz     .L_tail_loop

.L_reduce:
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2          # scalar sum in %xmm2[0]

    vsqrtsd %xmm2, %xmm2, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
