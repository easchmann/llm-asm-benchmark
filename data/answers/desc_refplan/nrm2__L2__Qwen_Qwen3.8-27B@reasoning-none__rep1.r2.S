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
    vextractf128 $1, %ymm0, %ymm1  # ymm1 = [s2, s3]
    vaddpd   %ymm1, %ymm0, %ymm0   # ymm0 = [s0+s2, s1+s3, *, *]

    # Extract low 128 bits into xmm1
    vextractf128 $0, %ymm0, %xmm1
    # xmm1 = [a, b] where a=s0+s2, b=s1+s3
    # Add a + b
    # Use shufpd to broadcast and add, or use unpack
    # movlpd %xmm1, %xmm0  -> low 64 bits
    # movhpd %xmm1, %xmm0  -> high 64 bits
    # Then add
    # Simpler: use haddpd or just extract
    # Let's use: move low double to xmm0, high double to xmm1, add
    movlpd  %xmm1, %xmm0    # xmm0 = [a, *]
    movhpd  %xmm1, %xmm1    # xmm1 = [b, b]
    vaddsd  %xmm1, %xmm0, %xmm0
    # Now xmm0 = a + b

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
