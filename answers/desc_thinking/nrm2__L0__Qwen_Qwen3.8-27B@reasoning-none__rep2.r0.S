    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    testq   %rdi, %rdi
    je      .Lzero

    movq    %rdi, %r10          # r10 = n (save)
    movq    %rsi, %r11          # r11 = pointer

    # Number of 4-element chunks
    movq    %rdi, %r12
    shrq    $2, %r12            # r12 = n / 4

    vxorps  %ymm0, %ymm0, %ymm0

.Lloop:
    testq   %r12, %r12
    je      .Lrem
    vmovupd %ymm1, (%r11)
    vmulpd  %ymm1, %ymm1, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm0
    addq    $32, %r11
    decq    %r12
    jne     .Lloop

.Lrem:
    # r11 points to the first remaining element
    # number of remaining = n % 4
    andq    $3, %r10            # r10 = n % 4
    testq   %r10, %r10
    je      .Lhsum

.Lrem_loop:
    testq   %r10, %r10
    je      .Lhsum
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm2
    # Add to ymm0's first lane
    # Extract first lane
    vextractf128 $0, %ymm0, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm3
    vinsertf128 $0, %xmm3, %ymm0, %ymm0
    addq    $8, %r11
    decq    %r10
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
    # Unpack and add
    # Take first double: a+c, second: b+d
    vextractf128 $0, %xmm1, %xmm3  # just to get xmm1 in xmm form... 
    # Actually xmm1 is already 128-bit. 
    # Move second element to xmm2
    movhlps %xmm1, %xmm2     # xmm2 = [b+d, b+d]
    vaddsd  %xmm1, %xmm2, %xmm1  # xmm1[0] = (a+c) + (b+d)
    
    # Now sqrt
    vsqrtsd %xmm1, %xmm1, %xmm0
    ret

.Lzero:
    vxorps  %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
