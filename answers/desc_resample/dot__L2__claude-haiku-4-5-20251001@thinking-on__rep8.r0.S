.text
.globl dot
.type dot, @function
dot:
    # rdi = n
    # rsi = x pointer
    # rdx = y pointer
    # Return value in xmm0 (double)
    
    test %rdi, %rdi
    jle .return_zero
    
    cmp $4, %rdi
    jl .scalar_loop
    
    # Use AVX2 for vectorized computation
    vpxor %ymm0, %ymm0, %ymm0  # Accumulator = 0
    
    mov %rdi, %rax
    shr $2, %rax               # rax = n / 4
    
.vector_loop:
    vmovupd (%rsi), %ymm1      # Load 4 doubles from x
    vmovupd (%rdx), %ymm2      # Load 4 doubles from y
    
    vfmadd231pd %ymm1, %ymm2, %ymm0  # ymm0 += ymm1 * ymm2
    
    add $32, %rsi
    add $32, %rdx
    
    dec %rax
    jnz .vector_loop
    
    # Horizontal sum: reduce 4 doubles in ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 128 bits [d3, d2]
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [d3+d1, d2+d0]
    
    # Sum the 2 remaining doubles in xmm0
    movapd %xmm0, %xmm1
    psrldq $8, %xmm1                # xmm1 = [0, d3+d1]
    addsd %xmm1, %xmm0              # xmm0.low = (d2+d0) + (d3+d1)
    
    # Handle remainder elements
    mov %rdi, %rcx
    and $3, %rcx
    jz .done
    
    mov %rcx, %rdi
    jmp .scalar_loop
    
.scalar_loop:
    test %rdi, %rdi
    jle .done
    
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jmp .scalar_loop
    
.return_zero:
    xorpd %xmm0, %xmm0
    
.done:
    vzeroupper
    ret
