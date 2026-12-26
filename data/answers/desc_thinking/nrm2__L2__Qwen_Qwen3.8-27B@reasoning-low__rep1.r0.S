    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    movq    %rdi, %rax
    shrq    $2, %rax                # rax = n / 4 (vector iterations)
    andq    $3, %rdi                # rdi = n % 4 (scalar remainder)

    xorps   %ymm0, %ymm0            # zero vector accumulator

    testq   %rax, %rax
    jz      .Lscalar_remainder

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    decq    %rax
    jnz     .Lvector_loop

    # Horizontal sum of ymm0 = [a, b, c, d]
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = [c, d]
    vextractf128 $0, %ymm0, %xmm2    # xmm2 = [a, b]
    vaddpd     %xmm1, %xmm2, %xmm2   # xmm2 = [a+c, b+d]
    vshufpd    $0x1, %xmm2, %xmm2, %xmm1  # xmm1 = [b+d, b+d]
    vaddsd     %xmm1, %xmm2, %xmm2   # xmm2[0] = a+b+c+d
    movsd      %xmm2, %xmm0

.Lscalar_remainder:
    testq   %rdi, %rdi
    jz      .Lfinal_sqrt

.Lscalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lscalar_loop

.Lfinal_sqrt:
    sqrtsd  %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
