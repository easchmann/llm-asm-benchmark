.globl dot
.text
dot:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    # rdx = y (pointer to array of doubles)
    # Return: xmm0 (result as double)
    
    # Check if n is 0
    test %rdi, %rdi
    jz .return_zero
    
    # Check if we can use AVX (n >= 4)
    cmp $4, %rdi
    jl .scalar_only
    
    # AVX version for n >= 4
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Calculate number of full 4-element chunks
    mov %rdi, %rax
    shr $2, %rax              # rax = n / 4
    
.avx_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    
    # Multiply and accumulate
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    # Advance pointers by 4 elements (32 bytes)
    add $32, %rsi
    add $32, %rdx
    
    # Continue until all 4-element chunks are processed
    dec %rax
    jnz .avx_loop
    
    # Horizontal reduction: sum the 4 doubles in ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    
    # Extract upper 128 bits and add to lower
    vextractf128 $1, %ymm0, %xmm1
    addpd %xmm1, %xmm0
    
    # Handle remaining elements (0-3)
    mov %rdi, %rax
    and $3, %rax              # rax = n % 4
    test %rax, %rax
    jz .done
    
    # Set rdi to remaining count for scalar loop
    mov %rax, %rdi
    jmp .scalar_loop

.scalar_only:
    # Handle scalar case for n < 4
    xorpd %xmm0, %xmm0
    
.scalar_loop:
    # Load one double from each array
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Advance pointers
    add $8, %rsi
    add $8, %rdx
    
    # Continue until all elements are processed
    dec %rdi
    jnz .scalar_loop

.done:
    # Clear upper bits of YMM registers for performance
    vzeroupper
    ret
    
.return_zero:
    xorpd %xmm0, %xmm0
    ret
