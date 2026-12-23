    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n (>= 1), rsi = x ; return sqrt(sum x[i]^2) in xmm0

    # zero accumulators (vxorpd works with ymm registers; vpxorpd does not exist)
    vxorpd  %ymm11, %ymm11, %ymm11
    vxorpd  %ymm12, %ymm12, %ymm12

    movq    %rdi, %rdx
    shrq    $3, %rdx              # blocks = n / 8
    andq    $7, %rdi              # tail = n % 8

    testq   %rdx, %rdx
    jz      .L_tail

.L_loop8:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm11, %ymm11

    vmovupd 32(%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm12, %ymm12

    addq    $64, %rsi
    decq    %rdx
    jnz     .L_loop8

.L_tail:
    xorl    %ecx, %ecx
    cmpl    $0, %edi
    je      .L_done

.L_tail_loop:
    vmovsd  (%rsi, %rcx, 8), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11
    incq    %rcx
    cmpq    %rcx, %rdi
    jne     .L_tail_loop

.L_done:
    vaddpd  %ymm12, %ymm11, %ymm11

    vextractf128 $1, %ymm11, %xmm0
    vaddpd  %xmm0, %xmm11, %xmm11
    vunpckhpd %xmm11, %xmm11, %xmm0
    vaddpd  %xmm0, %xmm11, %xmm11    # scalar sum in xmm11[0]

    vsqrtsd %xmm11, %xmm11, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
