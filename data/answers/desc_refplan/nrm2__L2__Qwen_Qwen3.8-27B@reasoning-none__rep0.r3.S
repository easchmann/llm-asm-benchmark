    .globl nrm2
    .type nrm2, @function

nrm2:
    # n in rdi, x in rsi
    # Result in xmm0

    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = [0,0,0,0]

    # Check if n >= 4
    cmpq    $4, %rdi
    jb      .Lonly_scalar

    # rax = n & ~3 (number of elements to process in vector loop)
    movq    %rdi, %rax
    andq    $-4, %rax

    # rdx = byte offset
    xorl    %edx, %edx

.Lvec_loop:
    vmovupd (%rsi, %rdx, 1), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rdx
    cmpq    %rax, %rdx
    jl      .Lvec_loop

    # Reduce ymm0 to scalar in xmm0
    # ymm0 = [a, b, c, d]
    # Extract upper 128 bits: c, d
    vextractf128 $1, %ymm0, %xmm1
    # Add lower 128 bits (a, b) and upper (c, d)
    vaddpd  %xmm1, %xmm0, %xmm0   # xmm0 = [a+c, b+d]

    # Now reduce [p, q] to p+q where p = low double, q = high double
    # We need to shuffle the upper double to the lower position
    # Use vpermilps to swap the two double-precision elements
    # xmm0 as 32-bit lanes: [p_lo, p_hi, q_lo, q_hi]
    # We want [q_lo, q_hi, ...] in the low position
    # vpermilps with 0b11_10_11_10 = 0xEE gives [q_lo, q_hi, q_lo, q_hi]
    # In AT&T: vpermilps $imm8, %src, %dst
    vmovapd %xmm0, %xmm1
    vpermilps $0xEE, %xmm1, %xmm1   # xmm1 low 64 bits = q

    # Add p + q
    vaddsd  %xmm1, %xmm0, %xmm0

    # Set up scalar loop for remaining elements
    # rax = number of elements processed (multiple of 4)
    # We need to start from element rax to n-1
    leaq    (%rsi, %rax, 8), %r8   # r8 = &x[rax]
    movq    %rax, %rdx              # rdx = current element index

.Lscalar_loop:
    cmpq    %rdi, %rdx
    jge     .Ldone
    vmovsd  (%r8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rdx
    addq    $8, %r8
    jmp     .Lscalar_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.Lonly_scalar:
    vpxor   %xmm0, %xmm0, %xmm0
    xorl    %edx, %edx
    leaq    (%rsi), %r8

.Lscalar_loop2:
    cmpq    %rdi, %rdx
    jge     .Ldone2
    vmovsd  (%r8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rdx
    addq    $8, %r8
    jmp     .Lscalar_loop2

.Ldone2:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
