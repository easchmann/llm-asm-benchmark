    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Returns result in xmm0

    # Save x and y pointers in callee-saved registers since we need them
    # throughout both the vector and scalar loops.
    movq    %rsi, %r8           # r8 = x
    movq    %rdx, %r9           # r9 = y

    # Compute n_aligned = n & ~3
    movq    %rdi, %rax
    andq    $-4, %rax           # rax = n_aligned

    # Zero the vector accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Vector loop: process 4 doubles at a time
    # rcx = 0
    xorl    %ecx, %ecx

1:
    cmpq    %rcx, %rax
    jge     2f

    # Load x[rcx..rcx+3] into ymm1
    vmovupd (%r8, %rcx, 8), %ymm1

    # Load y[rcx..rcx+3] into ymm2 and multiply
    vmovupd (%r9, %rcx, 8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1

    # Add to accumulator
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     1b

2:
    # Reduce ymm0 (4 doubles) to a scalar double in xmm0
    # ymm0 = [a, b, c, d] (little-endian: a is at lowest address)

    # Extract high 128 bits: [c, d]
    vextractf128 $1, %ymm0, %xmm1

    # Add high 128 bits to low 128 bits: [a+c, b+d]
    vaddpd  %xmm1, %xmm0, %xmm0

    # Shuffle to get [b+d, b+d]
    vshufpd $0x1, %xmm0, %xmm0, %xmm1

    # Add the two halves: (a+c) + (b+d)
    vaddsd  %xmm1, %xmm0, %xmm0

    # Scalar loop for remaining elements (from rax to n-1)
    # rcx = rax (number of elements already processed)

3:
    cmpq    %rcx, %rdi
    jge     4f

    # Load x[rcx] and multiply by y[rcx]
    vmovsd  (%r8, %rcx, 8), %xmm1
    vmulsd  (%r9, %rcx, 8), %xmm1, %xmm1

    # Add to accumulator
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $1, %rcx
    jmp     3b

4:
    vzeroupper
    ret

    .size dot, .-dot
