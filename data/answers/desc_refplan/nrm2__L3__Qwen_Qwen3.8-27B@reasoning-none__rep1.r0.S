    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # returns sqrt(sum x[i]^2) in xmm0

    vzeroupper
    vxorps  ymm0, ymm0, ymm0

    # rax = n & ~3
    movq    %rdi, %rax
    andq    $-4, %rax

    xorl    %ecx, %ecx

.Lvec_loop:
    cmpq    %rax, %rcx
    jge     .Lvec_done

    vmovupd ymm1, (%rsi, %rcx, 8), ymm1
    vmulps  ymm1, ymm1, ymm1
    vaddps  ymm0, ymm0, ymm1
    addq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm0 [a0, a1, a2, a3] to scalar
    vhaddps ymm0, ymm0, ymm0
    # ymm0 = [a0+a1, a2+a3, a0+a1, a2+a3]
    vextractf128 $0, ymm0, ymm1
    # ymm1 = [a0+a1, a2+a3, ...]
    vhaddps ymm1, ymm1, ymm1
    # ymm1[0] = a0+a1+a2+a3
    # Move to xmm0
    vmovsd  xmm0, ymm1

    # Scalar loop for remaining elements
    # i is in rcx, which is rax = n & ~3
    # We need to process from i=rax to i=n-1
    # But wait, rcx was used as index and now equals rax. Good.
    # Actually rcx was incremented in the loop, so after loop rcx == rax.
    # Now do scalar part from i = rax to n-1.
    
    # We need to be careful: use rcx as index, compare with rdi (n)
    # But rdi was overwritten? No, rdi still has n.
    # Wait, I used rdi only to load into rax. rdi still = n.
    
    # Scalar loop
.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Lscalar_done

    vmovsd  xmm1, (%rsi, %rcx, 8), xmm1
    vmulsd  xmm1, xmm1, xmm1
    vaddsd  xmm0, xmm0, xmm1
    addq    $1, %rcx
    jmp     .Lscalar_loop

.Lscalar_done:
    vsqrtsd xmm0, xmm0, xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
