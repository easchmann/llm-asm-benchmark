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
    vxorpd  %xmm2, %xmm2, %xmm2 # vector accumulator = 0.0

    # Vector loop: process 4 doubles at a time
1:
    cmp     $4, %r11
    jl      2f                  # if remaining < 4, skip to tail

    vloadupd %ymm0, (%rsi)
    vloadupd %ymm1, (%rdx)
    vmulpd   %ymm0, %ymm1, %ymm0
    vaddpd   %xmm2, %ymm0, %xmm2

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
    # Reduce vector accumulator ymm2 to scalar
    vmovapd  %xmm1, %ymm2       # xmm1 = [a0, a1]
    vextractf128 %xmm3, %ymm2, 1 # xmm3 = [a2, a3]
    vaddpd    %xmm1, %xmm3, %xmm1 # xmm1 = [a0+a2, a1+a3]
    vextractf128 %xmm3, %xmm1, 1 # xmm3 = [a1+a3, ...]
    vaddsd    %xmm1, %xmm3, %xmm1 # xmm1 = [(a0+a2)+(a1+a3), ...]
    addsd     %xmm1, %xmm0

    vzeroupper
    ret

    .size dot, .-dot
