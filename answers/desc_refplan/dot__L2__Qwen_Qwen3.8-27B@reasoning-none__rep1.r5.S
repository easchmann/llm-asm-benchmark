    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Returns result in xmm0

    # Save n in rcx
    movq    %rdi, %r10            # r10 = n

    # Compute n_aligned = n & ~3 (largest multiple of 4 <= n)
    movq    %rdi, %r11            # r11 = n
    andq    $-4, %r11             # r11 = n & -4

    # Check if we have at least 4 elements
    cmpq    $4, %r11
    jb      scalar_only           # if n < 4, skip vector part

    # Vector part: process 4 doubles at a time
    vpxor   %ymm0, %ymm0, %ymm0   # zero ymm0

    # Number of vector iterations = (n & -4) / 4
    shrq    $2, %r11              # r11 = number of 4-element groups

vector_loop:
    testq   %r11, %r11
    je      vector_done

    # Load and multiply 4 doubles from x and y
    vmovupd (%rsi), %ymm1
    vmulpd  (%rdx), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $32, %rsi
    addq    $32, %rdx

    decq    %r11
    jmp     vector_loop

vector_done:
    # Reduce ymm0 to scalar sum in xmm0
    # ymm0 has 4 doubles: [s0, s1] in low 128 bits, [s2, s3] in high 128 bits
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = high 128 bits = [s2, s3]
    vaddpd   %xmm1, %xmm0, %xmm0     # xmm0 = [s0+s2, s1+s3]

    # Now add the two lanes in xmm0
    # Use a shuffle or extract
    movhlps  %xmm0, %xmm1           # xmm1 = [s1+s3, s1+s3]
    vaddsd   %xmm1, %xmm0, %xmm0    # xmm0 = (s0+s2) + (s1+s3)

    # Now handle remaining scalar elements: n % 4
    andq    $3, %r10               # r10 = n % 4
    testq   %r10, %r10
    je      finish

    # rsi and rdx now point to the start of remaining elements
scalar_loop:
    testq   %r10, %r10
    je      finish

    vmulsd  (%rsi), %xmm0, %xmm1
    vmulsd  (%rdx), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx

    decq    %r10
    jmp     scalar_loop

finish:
    vzeroupper
    ret

scalar_only:
    # n < 4, so just do scalar loop
    vpxor   %xmm0, %xmm0, %xmm0      # zero xmm0

scalar_loop2:
    testq   %r10, %r10
    je      finish2

    vmulsd  (%rsi), %xmm0, %xmm1
    vmulsd  (%rdx), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx

    decq    %r10
    jmp     scalar_loop2

finish2:
    vzeroupper
    ret

    .size dot, .-dot
