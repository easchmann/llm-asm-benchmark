    .text
    .globl dot
    .type dot, @function

dot:
    # Arguments (System V AMD64):
    #   %rdi = n
    #   %rsi = x pointer
    #   %rdx = y pointer
    # Return in %xmm0

    mov     %rdi, %r11          # r11 = n (remaining count)

    # Initialize accumulators to zero
    vzeroupper
    vxorpd  %xmm0, %xmm0, %xmm0 # scalar tail accumulator = 0.0
    vxorpd  %ymm0, %ymm0, %ymm0 # vector accumulator = 0.0

    # Vector loop: process 4 doubles at a time
1:
    cmp     $4, %r11
    jl      2f                  # if remaining < 4, skip to tail

    vmovupd  %ymm1, (%rsi)
    vmovupd  %ymm2, (%rdx)
    vmulpd   %ymm1, %ymm2, %ymm1
    vaddpd   %ymm0, %ymm1, %ymm0

    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %r11
    jmp     1b

2:
    # Tail: process remaining r11 elements (0, 1, 2, or 3)
    test    %r11, %r11
    je      3f

    # Scalar loop for tail
    mov     %r11, %r10
5:
    test    %r10, %r10
    je      3f
    movsd   (%rsi), %xmm1
    add     $8, %rsi
    movsd   (%rdx), %xmm3
    add     $8, %rdx
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    dec     %r10
    jmp     5b

3:
    # Reduce vector accumulator ymm0 to scalar
    # ymm0 = [a0, a1, a2, a3]
    vmovapd  %ymm0, %xmm1       # xmm1 = low 128 bits = [a0, a1]
    vextractf128 %xmm2, %ymm0, 1 # xmm2 = high 128 bits = [a2, a3]
    vaddpd    %xmm1, %xmm2, %xmm1 # xmm1 = [a0+a2, a1+a3]
    # Now sum the two lanes of xmm1
    # Use shufpd to swap lanes then add scalar
    vshufpd  $1, %xmm1, %xmm1, %xmm2  # xmm2 = [a1+a3, a0+a2]
    vaddsd   %xmm1, %xmm2, %xmm1      # xmm1 = [(a0+a2)+(a1+a3), ...]
    addsd    %xmm1, %xmm0

    vzeroupper
    ret

    .size dot, .-dot
