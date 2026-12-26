    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Returns result in xmm0

    # Compute n & -4
    movq    $-4, %rax
    andq    %rdi, %rax
    movq    %rax, %r8        # r8 = n_aligned = n & -4

    # Clear vector accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    movq    $0, %rcx
.Lvec_loop:
    cmpq    %rcx, %r8
    jge     .Lvec_done

    lea     (%rsi, %rcx, 8), %rax   # &x[i]
    lea     (%rdx, %rcx, 8), %r9    # &y[i]

    vmovupd (%rax), %ymm1
    vmovupd (%r9), %ymm2
    vmulupd %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm0 to scalar
    # ymm0 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2, s3]
    vaddpd    %xmm1, %ymm0, %ymm0   # ymm0 = [s0+s2, s1+s3, s2, s3]
    # Now we want to add the two 128-bit halves of the lower part
    # The lower 128 bits of ymm0 are [s0+s2, s1+s3]
    # We need to sum these two doubles
    # Extract the lower 128 bits
    vextractf128 $0, %ymm0, %xmm0   # xmm0 = [s0+s2, s1+s3]
    # Now add the two doubles in xmm0
    # xmm0 = [a, b] where a = s0+s2, b = s1+s3
    # We want a + b
    # Use shufps or similar to duplicate
    # movhlps %xmm0, %xmm1  -> xmm1 = [b, b]
    # vaddsd %xmm1, %xmm0, %xmm0 -> xmm0 = [a+b, ...]
    movhlps   %xmm0, %xmm1           # xmm1 = [s1+s3, s1+s3]
    vaddsd    %xmm1, %xmm0, %xmm0   # xmm0 = [s0+s1+s2+s3, ...]

    # Scalar loop from n_aligned to n-1
    movq    %r8, %rax        # rax = current index (start of scalar part)
    movq    %rdi, %rcx       # rcx = n (end)

.Lscalar_loop:
    cmpq    %rax, %rcx
    jge     .Ldone

    vmovsd  (%rsi, %rax, 8), %xmm1
    vmulsd  (%rdx, %rax, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
