.text
.globl nrm2
.type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    movq    %rdi, %rcx          # rcx = n (for scalar tail)
    movq    %rdi, %rax
    andq    $-4, %rax            # rax = n & -4 (largest multiple of 4 <= n)

    # Zero accumulator ymm0
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vector loop: process rax elements in groups of 4
    testq   %rax, %rax
    jz      .Lscalar_tail

.Lvec:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    subq    $4, %rax
    jnz     .Lvec

    # Reduce ymm0 to get sum in xmm0
    # ymm0 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = [s2, s3]
    vaddpd   %xmm1, %xmm0, %xmm0   # xmm0 = [s0+s2, s1+s3]

    # xmm0 = [a, b] where a=s0+s2, b=s1+s3
    # Add a + b
    movhlps %xmm0, %xmm1    # xmm1 = [b, a]
    vaddsd  %xmm1, %xmm0, %xmm0  # xmm0 = a + b

.Lscalar_tail:
    # rsi points to x + 8*(n&-4)
    # Remaining elements: n - (n & -4) = n % 4
    movq    %rcx, %rax
    andq    $3, %rax

    testq   %rax, %rax
    jz      .Ldone

.Lscalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rax
    jnz     .Lscalar

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
