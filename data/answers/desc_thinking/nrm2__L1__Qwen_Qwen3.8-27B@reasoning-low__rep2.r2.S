    .globl nrm2
    .text
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return: sqrt(sum(x[i]^2)) in xmm0

    movq    %rdi, %r10        # r10 = n
    movq    %r10, %rcx
    shrq    $2, %rcx          # rcx = n / 4 (main loop count)
    andq    $3, %r10          # r10 = n % 4 (tail count)

    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = [0, 0, 0, 0]

    .align 16
.Lmain_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lmain_loop

    # Horizontal sum: ymm0 = [s0, s1, s2, s3]
    vhaddpd    %ymm0, %ymm0, %ymm0        # [s0+s1, s0+s1, s2+s3, s2+s3]
    vextractf128 $0, %ymm0, %xmm0        # xmm0 = [s0+s1, s0+s1]
    vextractf128 $1, %ymm0, %xmm1        # xmm1 = [s2+s3, s2+s3]
    addpd      %xmm1, %xmm0              # xmm0 = [total, total]

    # Tail: process remaining 0..3 scalar elements
    testq   %r10, %r10
    jz      .Ldone
.Ltail:
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    addq    $8, %rsi
    decq    %r10
    jnz     .Ltail

.Ldone:
    sqrtsd  %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
