.globl nrm2
.text
nrm2:
    # Input: n (%rdi), x (%rsi)
    # Preserve n and x for later use
    movq %rdi, %r10          # save n
    movq %rsi, %r11          # save x base pointer
    
    # Initialize accumulators to zero
    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator for main loop
    vxorpd %xmm1, %xmm1, %xmm1    # scalar accumulator for remainder
    
    # Compute n_vec4 = n / 4 (integer division)
    movq %r10, %rax
    shrq $2, %rax               # n_vec4 = n >> 2
    
    # Process main vectorized loop (4 elements at a time)
    testq %rax, %rax
    jz .Lremainder_start        # if n_vec4 == 0, skip
    
    movq %rax, %rcx             # loop counter
    xorl %eax, %eax             # offset index (in elements)
    
.Lvector_loop:
    vmovupd (%r11,%rax,8), %ymm2   # load 4 doubles
    vmulpd %ymm2, %ymm2, %ymm2     # square each element
    vaddpd %ymm2, %ymm0, %ymm0     # accumulate
    addq $4, %rax                  # advance 4 elements
    decq %rcx
    jnz .Lvector_loop
    
    # Horizontal reduction: sum 4 lanes into scalar
    vextractf128 $1, %ymm0, %xmm2  # get upper 2 doubles
    vaddpd %xmm2, %xmm0, %xmm0     # low + high (128-bit partial)
    vpermilpd $1, %xmm0, %xmm2     # swap the two doubles
    vaddsd %xmm2, %xmm0, %xmm0     # add the two lanes (scalar)
    
    # Add the vector accumulator result to the scalar sum
    vaddsd %xmm0, %xmm1, %xmm1
    
.Lremainder_start:
    # Compute remainder = n % 4
    movq %r10, %rax
    andq $3, %rax                  # rem = n & 3
    
    # Calculate starting offset for remainder (in elements)
    movq %r10, %rcx
    andq $-4, %rcx                 # n & ~3 = 4*floor(n/4)
    
    # Process remainder: handle 2 doubles if rem >= 2
    cmpq $2, %rax
    jl .Lscalar_only               # if rem < 2, skip SSE pair
    
    vmovupd (%r11,%rcx,8), %xmm2   # load 2 doubles
    vmulpd %xmm2, %xmm2, %xmm2     # square each
    vaddpd %xmm2, %xmm1, %xmm1     # accumulate
    addq $2, %rcx                  # advance 2 elements
    subq $2, %rax                  # rem -= 2
    
.Lscalar_only:
    # Process the last element if rem == 1
    testq %rax, %rax
    jz .Lfinal_sum
    
    movsd (%r11,%rcx,8), %xmm2     # load 1 double
    mulsd %xmm2, %xmm2             # square it
    vaddsd %xmm2, %xmm1, %xmm1     # add to sum
    
.Lfinal_sum:
    # Take square root of total sum
    sqrtsd %xmm1, %xmm0
    ret
