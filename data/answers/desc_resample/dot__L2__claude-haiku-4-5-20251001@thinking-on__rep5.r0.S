.globl dot
dot:
    # rdi = n
    # rsi = x (pointer to doubles)
    # rdx = y (pointer to doubles)
    
    xorpd %xmm0, %xmm0        # accumulator = 0.0
    
    cmp $4, %rdi
    jl scalar_loop
    
    # Vectorized loop for processing 4 doubles at a time
    vpxor %ymm1, %ymm1, %ymm1  # accumulator for vector operations (256 bits)
    
    mov %rdi, %rax            # rax = n
    shr $2, %rax              # rax = n / 4
    
    xor %rcx, %rcx            # loop counter
    
vector_loop:
    vmovupd (%rsi,%rcx,8), %ymm2    # load 4 doubles from x
    vmovupd (%rdx,%rcx,8), %ymm3    # load 4 doubles from y
    
    vmulpd %ymm3, %ymm2, %ymm2      # multiply
    vaddpd %ymm2, %ymm1, %ymm1      # accumulate
    
    add $4, %rcx              # rcx += 4
    cmp %rax, %rcx            # compare with number of 4-element chunks
    jl vector_loop
    
    # Horizontal sum of ymm1
    vextractf128 $1, %ymm1, %xmm2   # extract upper 128 bits to xmm2
    vaddpd %xmm2, %xmm1, %xmm1      # add to lower 128 bits
    
    # Now xmm1 has 2 doubles, need to sum them
    vpermilpd $1, %xmm1, %xmm2      # swap the two doubles
    addpd %xmm2, %xmm1              # add them
    
    movsd %xmm1, %xmm0              # move result to xmm0
    
    # Handle remaining elements
    mov %rdi, %rax            # rax = n
    and $3, %rax              # rax = n % 4
    
    test %rax, %rax
    jz done
    
scalar_remaining:
    movsd (%rsi,%rcx,8), %xmm1  # load x[i]
    mulsd (%rdx,%rcx,8), %xmm1  # multiply by y[i]
    addsd %xmm1, %xmm0         # add to accumulator
    
    inc %rcx
    dec %rax
    jnz scalar_remaining
    
    jmp done

scalar_loop:
    # Process all elements one by one
    xor %rcx, %rcx
    
scalar_loop_all:
    movsd (%rsi,%rcx,8), %xmm1  # load x[i]
    mulsd (%rdx,%rcx,8), %xmm1  # multiply by y[i]
    addsd %xmm1, %xmm0         # add to accumulator
    
    inc %rcx
    cmp %rcx, %rdi
    jg scalar_loop_all

done:
    vzeroupper                 # clear upper 128 bits of ymm registers
    ret
