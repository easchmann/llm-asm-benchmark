    .section .text
    .globl dot
    .type dot, @function
dot:
    # n in rdi, x in rsi, y in rdx
    # Result in xmm0

    # rax = n & -4
    movq    rax, rdi
    andq    $-4, rax

    # Zero the 256-bit accumulator
    vxorps  ymm0, ymm0, ymm0

    # If rax > 0, do vector loop
    testq   rax, rax
    je      .reduce

    # Set up pointers and iteration count for vector loop
    movq    r10, rsi            # r10 = x pointer
    movq    r11, rdx            # r11 = y pointer
    movq    r12, rax
    shrq    r12, 2              # number of 4-element iterations

.vloop:
    vmovupd ymm1, (r10)         # load 4 doubles from x
    vmulpd  ymm1, ymm1, ymm1    # Wait, need to load y separately
    # Fix: load y into a separate register
    # Let me redo this properly:

    # Actually let me restart the vector loop section:

    # I'll use:
    # vmovupd ymm1, (r10)   # x[i..i+3]
    # vmulpd ymm1, ymm1, ymm2  where ymm2 = y[i..i+3]
    # But I need to load y. Use ymm3 or reuse.

    # Let me just be careful:

    .vloop:
    vmovupd ymm1, (r10)         # x[i..i+3]
    vmovupd ymm3, (r11)         # y[i..i+3]  (use ymm3 to not clobber)
    vmulpd  ymm1, ymm1, ymm3   # ymm1 = x*y element-wise
    vaddpd  ymm0, ymm0, ymm1   # accumulate
    addq    $32, r10
    addq    $32, r11
    decq    r12
    jne     .vloop

.reduce:
    # Reduce ymm0 to scalar
    vextractf128 xmm1, ymm0, 1   # xmm1 = upper 128 bits
    vaddpd     xmm0, xmm0, xmm1  # xmm0 = [s0+s2, s1+s3]
    movhlps    xmm1, xmm0        # xmm1 = [s1+s3, s1+s3] (upper 64 bits)
    vaddsd     xmm0, xmm0, xmm1  # xmm0 = s0+s1+s2+s3

    # Scalar tail: n mod 4 elements
    movq    r8, rdi
    subq    r8, rax             # r8 = n & 3
    # r10, r11 now point to x[rax], y[rax]
    testq   r8, r8
    je      .done

.sloop:
    vmovsd  xmm1, (r10)         # x[i]
    vmovsd  xmm2, (r11)         # y[i]
    vmulpd  xmm1, xmm1, xmm2   # xmm1 = x[i]*y[i] (low 64 bits)
    vaddsd  xmm0, xmm0, xmm1   # accumulate
    addq    $8, r10
    addq    $8, r11
    decq    r8
    jne     .sloop

.done:
    vzeroupper
    ret

    .size dot, .-dot
