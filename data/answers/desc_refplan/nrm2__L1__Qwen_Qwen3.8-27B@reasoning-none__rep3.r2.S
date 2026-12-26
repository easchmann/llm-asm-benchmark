    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    # r8 = n
    # r9 = n & -4
    # rsi = pointer to x, advanced during loops
    # rdi = index counter

    mov    r8, rdi           # r8 = n
    mov    r9, rdi           # r9 = n
    and    r9, -4            # r9 = n & -4

    # Clear ymm0
    vpxor  ymm0, ymm0, ymm0

    # Vector loop
    xor    rdi, rdi          # rdi = 0

    # If r9 == 0, skip to scalar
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

    # Reduce ymm0 to xmm0
    # ymm0 has 4 doubles: [d0, d1, d2, d3] in the low-to-high lanes
    # We want to sum all four.
    
    # Add upper 128 bits to lower 128 bits
    vpermilpd xmm1, ymm0, $0x01   # xmm1 = [d2, d3] (extract upper 128 bits)
    vmovupd   xmm2, ymm0          # xmm2 = [d0, d1]
    vaddpd    xmm2, xmm2, xmm1    # xmm2 = [d0+d2, d1+d3]

    # Swap and add
    vpermilpd xmm1, xmm2, $0x01   # swap lanes: [d1+d3, d0+d2]
    vaddpd    xmm2, xmm2, xmm1    # xmm2 = [d0+d1+d2+d3, d0+d1+d2+d3]

    # Move to xmm0
    vmovupd   xmm0, xmm2

.Lscalar_start:
    # Scalar loop for remaining elements
    # rsi points to x + 8*(n & -4)
    # rdi = n & -4 (number of elements processed)
    # r8 = n
    
    # We need to process from rdi to r8-1
    # Use rdi as the running index, compare with r8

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
