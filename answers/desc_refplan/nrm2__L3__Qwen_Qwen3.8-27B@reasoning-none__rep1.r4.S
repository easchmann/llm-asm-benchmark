    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # returns sqrt(sum x[i]^2) in xmm0

    # Zero ymm0
    vxorps  ymm0, ymm0, ymm0

    # rax = n & ~3
    movq    %rdi, %rax
    andq    $-4, %rax

    xorl    %ecx, %ecx

.Lvec_loop:
    cmpq    %rax, %rcx
    jge     .Lvec_done

    vmovupd ymm1, (%rsi, %rcx, 8)
    vmulpd  ymm1, ymm1, ymm1
    vaddpd  ymm0, ymm0, ymm1
    addq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm0 [a0, a1, a2, a3] to scalar in xmm0
    # Add upper 128 bits to lower 128 bits
    # Get lower 128 bits into xmm1
    vextractf128 $1, ymm0, xmm1
    vmovupd   xmm2, ymm0
    vaddpd    xmm2, xmm2, xmm1
    # xmm2 = [a0+a2, a1+a3]
    # Now add the two lanes
    # Move upper double to xmm1
    vmovhpd   xmm1, xmm2
    vaddsd    xmm2, xmm2, xmm1
    # xmm2[0] = a0+a1+a2+a3
    vmovsd    xmm0, xmm2

    # Scalar loop for remaining elements
    # rcx = rax = n & ~3, need to process from rcx to n-1
.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Lscalar_done

    vmovsd  xmm1, (%rsi, %rcx, 8)
    vmulsd  xmm1, xmm1, xmm1
    vaddsd  xmm0, xmm0, xmm1
    addq    $1, %rcx
    jmp     .Lscalar_loop

.Lscalar_done:
    vsqrtsd xmm0, xmm0, xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
