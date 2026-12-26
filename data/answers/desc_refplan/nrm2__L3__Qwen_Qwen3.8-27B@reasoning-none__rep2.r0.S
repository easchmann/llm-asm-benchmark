    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Returns sqrt(sum(x[i]^2)) in xmm0

    mov    rax, rdi          # rax = n
    and    rax, -4           # rax = n & ~3 (largest multiple of 4 <= n)
    xor    rcx, rcx          # rcx = 0, index for vector loop
    vzeroall                  # clear all YMM registers, sets MMX state

    # Vector loop: process 4 doubles at a time
    # We'll accumulate squares in ymm0
    vmovapd ymm0, [rip - 4]  # won't work, use explicit clear

    # Let's do it properly
    vxorps ymm0, ymm0, ymm0  # ymm0 = 0.0 vector

    .Lvec_loop:
    cmp    rcx, rax
    jge    .Lvec_done
    # Load 4 doubles: x[rcx*8 .. rcx*8+31]
    vmovupd ymm1, 8*rcx(%rsi)  # unaligned load of 4 doubles
    vmulpd  ymm1, ymm1, ymm1   # square
    vaddpd  ymm0, ymm0, ymm1   # accumulate
    add     rcx, 4
    jmp     .Lvec_loop

    .Lvec_done:
    # Reduce ymm0 (4 doubles) to a single double in xmm0
    # Extract high 128 bits
    vextractf128 xmm1, ymm0, 1   # xmm1 = upper 128 bits (elements 2,3)
    # Now xmm0 = lower 128 (elements 0,1) from ymm0
    vmovapd xmm0, ymm0            # xmm0 = lower 128 bits
    # Add: xmm0 = [x0^2, x1^2] + [x2^2, x3^2]
    vaddpd  xmm0, xmm0, xmm1     # xmm0 = [x0^2+x2^2, x1^2+x3^2]
    # Now shuffle to add the two lanes
    # Permute to get [x1^2+x3^2, x0^2+x2^2]
    vpermilpd xmm1, xmm0, 1    # xmm1 = [lane1, lane0] swapped
    vaddpd  xmm0, xmm0, xmm1   # xmm0 = [sum_all, sum_all]

    # Now xmm0 contains the sum of squares in both lanes
    # Move to scalar if needed, or just use the low lane
    # Scalar loop for remaining elements
    mov    rcx, rax          # rcx = index where scalar loop starts
    mov    rdx, rdi          # rdx = n
    # rcx should start at n & ~3, which is rax
    # Actually we need to continue from where vector left off
    # rcx was incremented to rax in the vector loop, so rcx == rax now
    # That's correct.

    .Lscalar_loop:
    cmp    rcx, rdx
    jge    .Lscalar_done
    vmovsd  xmm1, 8*rcx(%rsi)
    vmulsd  xmm1, xmm1, xmm1
    vaddsd  xmm0, xmm0, xmm1
    add     rcx, 1
    jmp     .Lscalar_loop

    .Lscalar_done:
    # Take square root
    vsqrtsd xmm0, xmm0, xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
