    .section .text
    .globl dot
    .type dot, @function
dot:
    # n in rdi, x in rsi, y in rdx
    # Result in xmm0

    # rax = n & -4
    movq    %rdi, %rax
    andq    $-4, %rax

    # Zero the 256-bit accumulator
    vxorps  %ymm0, %ymm0, %ymm0

    # If rax > 0, do vector loop
    testq   %rax, %rax
    je      .reduce

    # Set up pointers and iteration count for vector loop
    movq    %rsi, %r10            # r10 = x pointer
    movq    %rdx, %r11            # r11 = y pointer
    movq    %rax, %r12
    shrq    $2, %r12              # number of 4-element iterations

.vloop:
    vmovupd %ymm0, 32(%r10)      # placeholder, will fix
    # Actually, let's do it properly:
    vmovupd (%r10), %ymm1        # x[i..i+3]
    vmovupd (%r11), %ymm3        # y[i..i+3]
    vmulpd  %ymm3, %ymm1, %ymm1  # ymm1 = x*y element-wise
    vaddpd  %ymm1, %ymm0, %ymm0  # accumulate
    addq    $32, %r10
    addq    $32, %r11
    decq    %r12
    jne     .vloop

.reduce:
    # Reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = upper 128 bits
    vaddpd     %xmm1, %xmm0, %xmm0  # xmm0 = [s0+s2, s1+s3]
    movhlps    %xmm0, %xmm1        # xmm1 = [s1+s3, s1+s3] (upper 64 bits moved to lower)
    vaddsd     %xmm1, %xmm0, %xmm0  # xmm0 = s0+s1+s2+s3

    # Scalar tail: n mod 4 elements
    movq    %rdi, %r8
    subq    %rax, %r8             # r8 = n & 3
    # r10, r11 now point to x[rax], y[rax]
    testq   %r8, %r8
    je      .done

.sloop:
    vmovsd  (%r10), %xmm1         # x[i]
    vmovsd  (%r11), %xmm2         # y[i]
    vmulpd  %xmm2, %xmm1, %xmm1   # xmm1 = x[i]*y[i]
    vaddsd  %xmm1, %xmm0, %xmm0   # accumulate
    addq    $8, %r10
    addq    $8, %r11
    decq    %r8
    jne     .sloop

.done:
    vzeroupper
    ret

    .size dot, .-dot
