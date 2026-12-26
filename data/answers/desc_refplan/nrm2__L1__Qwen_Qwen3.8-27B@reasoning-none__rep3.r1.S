    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    # Save the original pointer and n
    mov    r12, rsi          # r12 = x (base pointer)
    mov    r13, rdi          # r13 = n
    # But wait, we can't use r12, r13 as they are callee-saved!
    # The plan says "Only caller-saved registers are used; nothing is saved."
    # So we must be careful. Let's re-read the plan.
    
    # Actually, the plan says:
    # "rcx is the element index i, rax holds n & -4."
    # "ymm0 is the vector accumulator of squares, ymm1 a temporary."
    # "Only caller-saved registers are used; nothing is saved."
    
    # Caller-saved in System V x86-64: rax, rcx, rdx, rsi, rdi, r8-r11
    # So we can use r8, r9, r10, r11 freely.
    
    # Let's restart with correct register usage.
    
    # rdi = n, rsi = x (on entry)
    
    # We need:
    # - a pointer to x that we can advance (use rsi, but we need the original? No, we can just use rsi and advance it)
    # - n for comparison (use rdi, but we advance the index... actually we can use a different register for n)
    
    # Let's use:
    # r8 = n (total elements)
    # rsi = current pointer (starts at x, advanced by 8 per element in scalar, 32 in vector)
    # r9 = vector loop counter (number of elements processed, or use rdi as counter and rsi as pointer)
    
    # Actually, simpler:
    # r8 = n
    # r9 = n & -4 (vector part size in elements)
    # rsi = x pointer
    # rdi = vector index (0 to r9, step 4)
    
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

    add    rsi, 32           # advance pointer by 32 bytes (4 doubles)
    add    rdi, 4
    cmp    rdi, r9
    jl     .Lvector_loop

    # Reduce ymm0 to xmm0
    # ymm0 has 4 doubles: [d0, d1, d2, d3] in the low-to-high lanes
    # We want to sum all four.
    
    # Add upper 128 bits to lower 128 bits
    vextracthi128 xmm1, ymm0
    vmovupd   xmm2, ymm0
    vaddpd    xmm2, xmm2, xmm1

    # Now xmm2 has [d0+d2, d1+d3]
    # Swap and add
    vpermilpd xmm1, xmm2, 1   # swap lanes: [d1+d3, d0+d2]
    vaddpd    xmm2, xmm2, xmm1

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
    add    rsi, 8
    inc    rdi
    jmp    .Lscalar_loop

.Ldone:
    vsqrtsd  xmm0, xmm0, xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
