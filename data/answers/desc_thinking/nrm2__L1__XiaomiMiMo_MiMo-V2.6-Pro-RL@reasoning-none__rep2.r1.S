    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x ; returns sqrt(sum(x[i]^2)) in xmm0

    testq   %rdi, %rdi
    jle     .L_zero

    vpxor   %xmm9, %xmm9, %xmm9     # acc0 (ymm)
    vpxor   %xmm10, %xmm10, %xmm10  # acc1 (ymm)

    movq    %rdi, %rax
    andq    $7, %rax                # tail = n % 8
    shrq    $3, %rdi                # blocks = n / 8
    jz      .L_after8

.L_loop8:
    vmovupd (%rsi), %ymm0
    vmovupd 32(%rsi), %ymm1
    vmulpd  %ymm0, %ymm0, %ymm0
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm9, %ymm9
    vaddpd  %ymm1, %ymm10, %ymm10
    addq    $64, %rsi
    decq    %rdi
    jnz     .L_loop8

.L_after8:
    vaddpd  %ymm10, %ymm9, %ymm9    # merge accumulators

    cmpq    $4, %rax
    jl      .L_scal_setup

    vmovupd (%rsi), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm9, %ymm9
    addq    $32, %rsi
    subq    $4, %rax

.L_scal_setup:
    testq   %rax, %rax
    jz      .L_reduce

.L_scal:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm9, %xmm9
    addq    $8, %rsi
    decq    %rax
    jnz     .L_scal

.L_reduce:
    # vertical reduce ymm9 -> scalar
    vextractf128 $1, %ymm9, %xmm0   # high 128 -> xmm0
    vaddpd  %xmm0, %xmm9, %xmm9     # [a+b, c+d, ...]
    vunpckhpd %xmm9, %xmm9, %xmm0   # xmm0 = [c+d, ...]
    vaddsd  %xmm0, %xmm9, %xmm0     # total

    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.L_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
