    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # %rdi = n, %rsi = x -> return sqrt(sum(x[i]^2)) in %xmm0

    testq   %rdi, %rdi
    jz      .Lret0

    cmpq    $4, %rdi
    jb      .Lscalar

    vpxor   %ymm0, %ymm0, %ymm0
    movq    %rdi, %rcx
    shrq    $2, %rcx
1:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    decq    %rcx
    jnz     1b

    # tail (n % 4), accumulate in xmm2 (separate register!)
    movq    %rdi, %rcx
    andq    $3, %rcx
    vxorpd  %xmm2, %xmm2, %xmm2
    testq   %rcx, %rcx
    jz      3f
2:
    vmovsd  (%rsi), %xmm3
    vfmadd231sd %xmm3, %xmm3, %xmm2
    addq    $8, %rsi
    decq    %rcx
    jnz     2b
3:
    # Reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Add tail sum (xmm2) into scalar total
    vaddsd  %xmm2, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.Lscalar:
    vxorpd  %xmm0, %xmm0, %xmm0
4:
    vmovsd  (%rsi), %xmm1
    vfmadd231sd %xmm1, %xmm1, %xmm0
    addq    $8, %rsi
    decq    %rdi
    jnz     4b
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.Lret0:
    vxorpd  %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
