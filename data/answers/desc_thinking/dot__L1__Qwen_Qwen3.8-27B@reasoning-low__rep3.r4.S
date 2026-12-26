    .globl dot
    .type dot, @function

dot:
    # %rdi = n, %rsi = x, %rdx = y
    # Returns result in %xmm0

    movq    %rdi, %r10          # save n
    movq    %rdi, %r11
    andq    $3, %r11            # r11 = n mod 4
    shrq    $2, %rdi            # rdi = n / 4

    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator = 0

.Lmain_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  (%rdx), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rdi
    jnz     .Lmain_loop

.Ltail_loop:
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r11
    jnz     .Ltail_loop

    # Horizontal sum of 4 lanes in %ymm0
    vextractf128 $1, %ymm0, %xmm1       # xmm1 = [s2, s3]
    vextractf128 $0, %ymm0, %xmm0       # xmm0 = [s0, s1]
    vaddpd     %xmm1, %xmm0, %xmm0     # xmm0 = [s0+s2, s1+s3]
    vshufpd    $0x1, %xmm0, %xmm0, %xmm1  # xmm1 = [s1+s3, s0+s2]
    vaddpd     %xmm1, %xmm0, %xmm0     # xmm0 = [total, total]

    ret

    .size dot, . - dot
