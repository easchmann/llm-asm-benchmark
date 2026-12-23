    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    testq   %rdi, %rdi
    je      .Lzero

    # Use r15 and r14 as callee-saved registers, but save/restore them
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # r15 = n
    movq    %rsi, %r14          # r14 = x pointer

    # Number of 4-element chunks
    movq    %r15, %rcx
    shrq    $2, %rcx            # rcx = n / 4

    vxorps  %ymm0, %ymm0, %ymm0

.Lloop:
    testq   %rcx, %rcx
    je      .Lrem
    vmovupd %ymm1, (%r14)
    vmulpd  %ymm1, %ymm1, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm0
    addq    $32, %r14
    decq    %rcx
    jne     .Lloop

.Lrem:
    # r14 points to the first remaining element
    # number of remaining = n % 4
    andq    $3, %r15            # r15 = n % 4
    testq   %r15, %r15
    je      .Lhsum

.Lrem_loop:
    testq   %r15, %r15
    je      .Lhsum
    vmovsd  (%r14), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm2
    # Add to ymm0's first lane
    # Extract first lane
    vextractf128 $0, %ymm0, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm3
    vinsertf128 $0, %xmm3, %ymm0, %ymm0
    addq    $8, %r14
    decq    %r15
    jne     .Lrem_loop

.Lhsum:
    # Horizontal sum of ymm0: sum all 4 doubles
    # ymm0 = [a, b, c, d]
    # We want a+b+c+d
    # Move high 128 bits
    vextractf128 $1, %ymm0, %xmm2
    # Low 128 bits
    vextractf128 $0, %ymm0, %xmm1
    # Add: xmm1 = [a, b], xmm2 = [c, d]
    # Add element-wise: xmm1 = [a+c, b+d]
    vaddpd  %xmm1, %xmm2, %xmm1
    # Now xmm1 = [a+c, b+d]
    # Move second element to xmm2
    movhlps %xmm1, %xmm2     # xmm2 = [b+d, b+d]
    vaddsd  %xmm1, %xmm2, %xmm1  # xmm1[0] = (a+c) + (b+d)
    
    # Now sqrt
    vsqrtsd %xmm1, %xmm1, %xmm0

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    ret

.Lzero:
    vxorps  %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
