    .text
    .globl dot
    .type  dot, @function
dot:
    # System V AMD64: rdi = n, rsi = x, rdx = y
    # Return sum_i x[i]*y[i] in xmm0

    vxorpd  %xmm0, %xmm0, %xmm0

    movq    %rdi, %rcx
    andq    $3, %rcx        # rcx = n & 3 (remainder)
    movq    %rdi, %rax
    shrq    $2, %rax        # rax = n / 4

    testq   %rax, %rax
    jz      .Lscalar        # fewer than 4 elements -> skip vector loop

    vpxor   %ymm1, %ymm1, %ymm1   # vector accumulator

.Lymm:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rax
    jnz     .Lymm

    # Horizontal reduction of ymm1 into scalar in xmm0.
    vextractf128 $1, %ymm1, %xmm5   # xmm5 = upper 2 doubles
    vaddpd   %xmm1, %xmm5, %xmm5    # xmm5 = 2 partial sums
    vpermilpd $1, %xmm5, %xmm4      # swap the two doubles
    vaddsd   %xmm4, %xmm5, %xmm0    # scalar sum in low 64 bits

.Lscalar:
    testq   %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    ret

    .size   dot, .-dot
