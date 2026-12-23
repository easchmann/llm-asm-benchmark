    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Returns result in xmm0

    # n is at least 1
    # rsi = x pointer, rdx = y pointer

    # Zero the scalar accumulator
    vxorpd  %xmm0, %xmm0, %xmm0

    # Scalar loop: process one double at a time
    # rcx = 0
    xorl    %ecx, %ecx

1:
    cmpq    %rcx, %rdi
    jge     2f

    # Load x[rcx] into xmm1
    vmovsd  (%rsi, %rcx, 8), %xmm1
    # Multiply by y[rcx]
    vmulsd  (%rdx, %rcx, 8), %xmm1
    # Add to accumulator
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rcx
    jmp     1b

2:
    vzeroupper
    ret

    .size dot, .-dot
