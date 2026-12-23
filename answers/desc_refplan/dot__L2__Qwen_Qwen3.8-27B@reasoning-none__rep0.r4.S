    .section .text
    .globl dot
    .type dot, @function

dot:
    # System V AMD64 calling convention:
    #   rdi = n
    #   rsi = x (const double *)
    #   rdx = y (const double *)
    #   Result returned in xmm0 (double)

    # Save n in rcx
    movq    %rdi, %rcx

    # Initialize accumulator to zero
    vpxorq  %ymm0, %ymm0, %ymm0

    # Compute n & -4 (largest multiple of 4 <= n)
    movq    %rdi, %rax
    andq    $-4, %rax

    # Vectorized loop: process 4 doubles per iteration
    # rax holds the count of elements to process in vector chunks (multiple of 4)
    .Lvec_loop:
    cmpl    $0, %eax
    jle     .Lvec_done

    vmovupd (%rsi), %ymm1          # load 4 doubles from x
    vmulpd  (%rdx), %ymm1, %ymm1  # multiply by 4 doubles from y
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate

    addq    $32, %rsi              # advance x pointer by 32 bytes (4 * 8)
    addq    $32, %rdx              # advance y pointer by 32 bytes
    subq    $4, %rax               # decrement by 4

    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm0 (4 doubles) to a single scalar in xmm0
    # ymm0 contains [a, b, c, d] in the four 64-bit lanes
    # vextractf128 xmm1, ymm0, 1 gives [c, d]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
    vaddpd   %xmm1, %xmm0, %xmm1    # xmm1 = [a+c, b+d]

    # Now add the two 64-bit halves of xmm1
    # Use vshufpd to duplicate upper element
    vshufpd  $1, %xmm1, %xmm1, %xmm2   # xmm2 = [b+d, b+d]
    vaddsd   %xmm2, %xmm1, %xmm0        # xmm0 = (a+c) + (b+d)

    # Now process the remaining n % 4 elements
    # The number of elements already processed is (n / 4) * 4
    # rsi and rdx now point to x[4*(n/4)] and y[4*(n/4)]
    # We need to process from index (n/4)*4 to n-1
    # remaining = n - (n & -4) = n % 4

    # Compute remaining elements
    movq    %rcx, %r8
    subq    %rax, %r8          # r8 = n - (n & -4) = n % 4

    # Scalar loop for remaining elements
.Lscalar_loop:
    testq   %r8, %r8
    jle     .Ldone

    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %r8

    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
