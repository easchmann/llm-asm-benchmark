    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    mov    rcx, rdi          # rcx = n (element index counter for scalar part later)
    mov    rax, rdi          # rax = n
    and    rax, -4           # rax = n & -4 (number of elements in vector part)

    # Clear ymm0 accumulator
    vpxor  ymm0, ymm0, ymm0

    # Vector loop: process 4 doubles at a time
    # rsi points to x, rcx is not used here yet; use rdx as temp? 
    # Actually, let's use a different approach:
    # We'll use rsi as the pointer, and a counter.
    # But we need to preserve rsi for the scalar part? No, we can recompute.
    # Let's use r12 for the base pointer? No, caller-saved only.
    # We can use rdi as counter for vector loop.
    
    # Let me restructure:
    # rax = n & -4 (vector count)
    # Use rdi as the vector loop counter (starts at 0, goes to rax)
    # rsi is the base pointer, we'll increment it
    
    xor    rdi, rdi          # rdi = 0 (vector index, in elements)
    
    # If rax is 0, skip vector loop
    cmp    rax, 0
    je     .Lscalar_start

.Lvector_loop:
    # Load 4 doubles from rsi + 8*rdi... but rsi should track the pointer
    # Actually, let's just increment rsi by 32 each iteration
    vmovupd  ymm1, (%rsi)
    vmulpd   ymm1, ymm1, ymm1
    vaddpd   ymm0, ymm0, ymm1
    
    add    rsi, 32           # move to next 4 doubles
    add    rdi, 4
    cmp    rdi, rax
    jl     .Lvector_loop

    # Now rsi points to x + (n & -4) * 8, which is x + 8*(n & -4)
    # We need to go back to x for the scalar part, or just continue from here
    # Actually, for the scalar part, we want to start from x + (n & -4)
    # But rsi is already at x + (n & -4) * 8, so that's correct.
    # However, we need to know how many scalar elements remain: n - (n & -4)
    
    # Reduce ymm0: add upper 128 to lower 128
    # ymm0 = [a, b, c, d] where a is low double (elements 0-1 of the 4, etc.)
    # Actually, ymm0 contains 4 doubles: x0^2, x1^2, x2^2, x3^2 in lanes 0,1,2,3
    # We need to sum all 4.
    
    # Add upper 128-bit half to lower
    vextracthi128  xmm1, ymm0, 0
    vmovupd  xmm2, ymm0           # low 128 bits
    vaddpd   xmm2, xmm2, xmm1
    
    # Now xmm2 = [x0^2 + x2^2, x1^2 + x3^2]
    # Add the two lanes
    vmovupd  xmm1, xmm2
    shufpd   xmm1, xmm1, 1       # swap: [x1^2+x3^2, x0^2+x2^2]
    vaddpd   xmm2, xmm2, xmm1
    
    # Move result to xmm0
    vmovupd  xmm0, xmm2

.Lscalar_start:
    # Scalar loop for remaining elements
    # rsi points to x + 8*(n & -4)
    # rcx = n (total elements)
    # rdi = n & -4 (elements processed in vector part)
    # Number of scalar elements = n - (n & -4)
    
    # Let's use rdx as counter for scalar elements
    sub    rdi, 0             # rdi still holds n & -4
    mov    rdx, rsi           # save current rsi? No, rsi is the pointer
    # Actually, let's just loop from current rsi while we've processed < n elements
    # We've processed rdi elements, total n, so n - rdi elements remain
    
    mov    r12d, 0            # can't use r12, it's callee-saved!
    
    # Use a different approach: loop while rdi < rcx
    # rdi = number of elements processed so far (starts at n & -4)
    # rcx = n
    # rsi = pointer to next element
    
.Lscalar_loop:
    cmp    rdi, rcx
    jae    .Ldone
    
    vmulsd   xmm1, (%rsi), 1
    vaddsd   xmm0, xmm0, xmm1
    add    rsi, 8
    inc    rdi
    jmp    .Lscalar_loop

.Ldone:
    vsqrtsd  xmm0, xmm0, xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
