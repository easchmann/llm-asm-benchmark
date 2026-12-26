    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    # Save n and compute vector loop bound
    mov    r8, rdi
    mov    r9, rdi
    and    r9, $~3            # r9 = n & ~3 (largest multiple of 4 <= n)

    # Clear vector accumulator
    vpxor  ymm0, ymm0, ymm0

    # rdi = 0 (vector loop counter)
    xor    rdi, rdi

    # If r9 == 0, skip vector loop
    test   r9, r9
    jz     .Lscalar_start

.Lvector_loop:
    # Load 4 doubles from rsi
    vmovupd  ymm1, (rsi)
    vmulpd   ymm1, ymm1, ymm1
    vaddpd   ymm0, ymm0, ymm1

    add    rsi, $32          # advance pointer by 32 bytes (4 doubles)
    add    rdi, $4
    cmp    rdi, r9
    jl     .Lvector_loop

    # Reduce ymm0 to a scalar sum in xmm0
    # ymm0 = [d0, d1, d2, d3] (low to high)
    # Extract upper 128 bits: [d2, d3]
    vpermilpd xmm1, ymm0, $0x01   # xmm1 = [d2, d3]
    # Get lower 128 bits: [d0, d1]
    vmovupd   xmm2, ymm0          # xmm2 = [d0, d1]
    # Add: [d0+d2, d1+d3]
    vaddpd    xmm2, xmm2, xmm1

    # Horizontal reduction: [d0+d1+d2+d3, d0+d1+d2+d3]
    vpermilpd xmm1, xmm2, $0x01   # swap: [d1+d3, d0+d2]
    vaddpd    xmm2, xmm2, xmm1

    # Move result to xmm0
    vmovupd   xmm0, xmm2

.Lscalar_start:
    # Scalar loop for remaining elements
    # rdi = number of elements processed in vector loop (= r9)
    # rsi = pointer to x + 8*r9
    # r8 = n
    # We need to process elements from index rdi to n-1

.Lscalar_loop:
    cmp    rdi, r8
    jae    .Ldone

    vmulsd   xmm1, (rsi)
    vaddsd   xmm0, xmm0, xmm1
    add    rsi, $8
    inc    rdi
    jmp    .Lscalar_loop

.Ldone:
    vsqrtsd  xmm0, xmm0, xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
