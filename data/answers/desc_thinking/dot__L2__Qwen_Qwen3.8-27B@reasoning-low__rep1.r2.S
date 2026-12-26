    .text
    .globl dot
    .type dot, @function
    .size dot, .-dot

dot:
    # rdi = n, rsi = x, rdx = y
    # Return: xmm0

    movq    %rdi, %r8           # r8 = n
    movq    %rdi, %rcx
    shrq    $2, %rcx            # rcx = n / 4 (main loop count)
    andq    $3, %r8             # r8  = n % 4 (remainder count)

    vxorpd  %ymm0, %ymm0, %ymm0  # 256-bit accumulator = 0

    # Main loop: 4 doubles per iteration
.Lmain:
    vmovapd (%rsi), %ymm1       # ymm1 = x[i..i+3]
    vmulpd  (%rdx), %ymm1, %ymm1  # ymm1 = ymm1 * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0   # ymm0 += ymm1
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lmain

    # Horizontal sum: reduce ymm0 [a,b,c,d] to scalar
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
    addpd   %xmm1, %xmm0            # xmm0 = [a+c, b+d]
    movhlps %xmm0, %xmm1            # xmm1[0] = b+d
    addsd   %xmm1, %xmm0            # xmm0[0] = a+b+c+d

    # Scalar remainder: 0 to 3 elements
.Lrem:
    testq   %r8, %r8
    jz      .Ldone
    movsd   (%rsi), %xmm2
    mulsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jmp     .Lrem
.Ldone:
    ret
