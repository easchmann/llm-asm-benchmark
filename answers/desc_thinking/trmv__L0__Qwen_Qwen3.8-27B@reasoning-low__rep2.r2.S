    .text
    .globl trmv
    .type trmv, @function

trmv:
    pushq   r12
    pushq   r13

    movq    r10, rdi          # r10 = n
    testq   r10, r10
    jle     .Ldone

    xorq    r8, r8            # r8 = i (outer loop counter)

.Louter:
    # r11 = &L[i * n]
    movq    r12, r8
    imulq   r12, r10
    leaq    r11, [rsi + r12*8]

    # r13 = &x[0]
    movq    r13, rdx

    # count = i + 1
    movq    r12, r8
    incq    r12

    # r9 = scalar tail count, r12 = AVX iteration count
    movq    r9, r12
    andq    r9, $3
    shrq    r12, $2

    vxorps  ymm0, ymm0, ymm0      # AVX accumulator = 0
    vxorps  xmm1, xmm1, xmm1      # scalar tail accumulator = 0

.Linner_avx:
    testq   r12, r12
    jz      .Linner_scalar
    vmovupd ymm2, [r11]           # ymm2 = L[row + 4*m + 0..3]
    vmulpd  ymm2, ymm2, [r13]    # ymm2 = L[...] * x[4*m + 0..3]
    vaddpd  ymm0, ymm0, ymm2     # ymm0 += ymm2
    addq    r11, $32
    addq    r13, $32
    decq    r12
    jmp     .Linner_avx

.Linner_scalar:
    testq   r9, r9
    jz      .Linner_done
    vmovsd  xmm2, [r11]
    vmulsd  xmm2, xmm2, [r13]
    vaddsd  xmm1, xmm1, xmm2
    addq    r11, $8
    addq    r13, $8
    decq    r9
    jmp     .Linner_scalar

.Linner_done:
    # Horizontal sum of ymm0: [a, b, c, d] -> a+b+c+d
    vmovhpd   xmm3, ymm0          # xmm3 = [c, d]
    vaddpd    xmm0, xmm0, xmm3   # xmm0 = [a+c, b+d]
    vmovhlpd  xmm3, xmm0          # xmm3 = b+d
    vaddsd    xmm0, xmm0, xmm3   # xmm0 = a+b+c+d

    # Add scalar tail
    vaddsd    xmm0, xmm0, xmm1

    # Store to y[i]
    vmovsd    [rcx + r8*8], xmm0

    incq    r8
    cmpq    r8, r10
    jl      .Louter

.Ldone:
    popq    r13
    popq    r12
    ret

    .size trmv, .-trmv
