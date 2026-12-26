.globl nrm2
nrm2:
    # Input: rdi = n (number of elements)
    #        rsi = x (pointer to double array)
    # Output: xmm0 = result (double)
    
    vxorpd %ymm0, %ymm0, %ymm0  # accumulator = 0
    xor %rax, %rax               # index = 0
    
.loop:
    # Check if we can process 4 more elements
    mov %rdi, %rcx
    sub %rax, %rcx              # rcx = remaining elements
    cmp $4, %rcx
    jl .remainder
    
    # Load 4 doubles and add their squares to accumulator
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $4, %rax
    jmp .loop
    
.remainder:
    # Process remaining 0-3 elements
    test %rcx, %rcx
    jz .finalize
    
    # Load one element, square it, add to accumulator
    vmovsd (%rsi,%rax,8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    add $1, %rax
    dec %rcx
    jmp .remainder
    
.finalize:
    # Horizontal add within 128-bit lanes
    # ymm0 = [a, b, c, d] -> [a+b, a+b, c+d, c+d]
    vhaddpd %ymm0, %ymm0, %ymm0
    
    # Extract upper 128-bit lane [c+d, c+d] into xmm1
    vextractf128 $1, %ymm0, %xmm1
    
    # Add lower and upper lanes: [a+b+c+d, ...]
    vaddpd %xmm1, %xmm0, %xmm0
    
    # Take square root of the scalar result
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    ret
