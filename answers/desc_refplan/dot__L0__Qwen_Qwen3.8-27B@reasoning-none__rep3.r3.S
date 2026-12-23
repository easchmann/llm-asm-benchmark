    .text
    .globl dot
    .type dot, @function

dot:
    # System V: rdi = n, rsi = x, rdx = y
    # Return: xmm0

    # Save x, y, n in caller-saved registers
    movq    %rsi, %r8           # r8 = x
    movq    %rdx, %r9           # r9 = y
    movq    %rdi, %r10          # r10 = n

    # Compute scalar_start = n & -4 (largest multiple of 4 <= n)
    movq    %r10, %r11
    andq    $-4, %r11           # r11 = n & -4

    # Number of vector groups (each group = 4 doubles)
    movq    %r11, %rax
    shrq    $2, %rax            # rax = number of 4-element groups

    # Clear vector accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Vector loop
    testq   %rax, %rax
    jle     .Lscalar_only

    # Use rcx for x pointer, rdx for y pointer
    movq    %r8, %rcx           # rcx = x pointer
    movq    %r9, %rdx           # rdx = y pointer

    .Lvec_loop:
        vmovupd (%rcx), %ymm1
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $32, %rcx
        addq    $32, %rdx
        decq    %rax
        jne     .Lvec_loop

    # Reduce ymm0 to scalar in xmm0
    vextracti128 $1, %ymm0, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0
    vshufpd   $1, %xmm0, %xmm0, %xmm1
    vaddsd    %xmm1, %xmm0, %xmm0

.Lscalar_only:
    # Scalar tail from index r11 to n-1
    cmpq    %r10, %r11
    je      .Ldone

    # Use rcx for x scalar pointer, rdx for y scalar pointer
    leaq    0(%r8, %r11, 8), %rcx
    leaq    0(%r9, %r11, 8), %rdx

    .Lscalar_loop:
        vmovsd  (%rcx), %xmm1
        vmulsd  (%rdx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rcx
        addq    $8, %rdx
        addq    $1, %r11
        cmpq    %r10, %r11
        jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
