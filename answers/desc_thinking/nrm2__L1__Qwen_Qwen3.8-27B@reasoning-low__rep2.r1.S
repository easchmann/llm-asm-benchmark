    .globl nrm2
    .text
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return: sqrt(sum(x[i]^2)) in xmm0

    movq    %rdi, %r8           # r8 = n (saved for tail)
    andq    $-4, %rdi           # rdi = n & ~3
    shrq    $2, %rdi            # rdi = count of 4-element chunks

    vpxor   %ymm0, %ymm0, %ymm0  # vector accumulator = 0

    .align 16
.Lmain_loop:
    vmovupd 0*(%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    decq    %rdi
    jnz     .Lmain_loop

    # Horizontal sum using vhaddpd
    vhaddpd    %ymm0, %ymm0, %ymm0     # [s0+s1, s0+s1, s2+s3, s2+s3]
    vhaddpd    %ymm0, %ymm0, %ymm0     # [total, total, total, total]
    vextractf128 $0, %ymm0, %xmm0      # xmm0 = [total, total]

    # Tail: process remaining 0..3 elements
    movq    %r8, %r9
    andq    $3, %r9

.Ltail_loop:
    movsd   0*(%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    addq    $8, %rsi
    decq    %r9
    jnz     .Ltail_loop

    sqrtsd  %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
