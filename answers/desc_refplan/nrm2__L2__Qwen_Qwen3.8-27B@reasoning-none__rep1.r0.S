.text
.globl nrm2
.type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Save n in rcx, compute n&-4 in rax
    movq    %rdi, %rcx
    movq    %rdi, %rax
    andq    $-4, %rax

    vzeroall %ymm0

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

    # Reduce ymm0 to xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vextractf128 $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_tail:
    # rsi points to start of scalar tail
    # Number of scalar elements: n - (original n & -4)
    # rax is now 0 if vector loop ran, else original n&-4
    # Let's compute remaining = n - (n & -4) = n % 4
    # We can use: movq %rcx, %rax; andq $3, %rax to get n%4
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
