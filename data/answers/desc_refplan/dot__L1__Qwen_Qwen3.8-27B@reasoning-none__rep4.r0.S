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
    vmulupd (%r9), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm0 to scalar
    # ymm0 = [s0, s1, s2, s3]
    vextracti128 $1, %ymm0, %ymm1   # ymm1.xmm1 = [s2, s3]
    vaddpd    %ymm1, %xmm0, %xmm0   # xmm0 = [s0+s2, s1+s3]
    movhlps   %xmm0, %xmm1           # xmm1 = [s1+s3, s1+s3]
    vaddsd    %xmm1, %xmm0, %xmm0   # xmm0 = [s0+s1+s2+s3, ...]

    # Scalar loop from n_aligned to n-1
    movq    %r8, %rax        # rax = current index (start of scalar part)
    movq    %rdi, %rcx       # rcx = n (end)

.Lscalar_loop:
    cmpq    %rax, %rcx
    jge     .Ldone

    vmulsd  (%rdx, %rax, 8), %xmm0, %xmm0
    vaddsd  (%rsi, %rax, 8), %xmm0, %xmm0

    incq    %rax
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
