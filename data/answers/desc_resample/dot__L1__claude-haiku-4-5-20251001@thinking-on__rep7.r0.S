.text
.globl dot

dot:
    xorpd %xmm0, %xmm0      # Initialize result to 0.0
    
    cmp $4, %rdi            # Check if n < 4
    jl .scalar_loop
    
    # Vector processing for n >= 4
    vxorpd %ymm0, %ymm0, %ymm0
    
    mov %rdi, %rax
    shr $2, %rax            # rax = n / 4
    
.vector_loop:
    vmovupd (%rsi), %ymm1   # Load 4 x values
    vmovupd (%rdx), %ymm2   # Load 4 y values
    vfmadd231pd %ymm2, %ymm1, %ymm0  # ymm0 += ymm1 * ymm2
    
    add $32, %rsi
    add $32, %rdx
    dec %rax
    jnz .vector_loop
    
    # Reduce ymm0 to xmm0
    # Extract high 128 bits and add to low
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    
    # Horizontal sum of two doubles in xmm0
    # xmm0[1] is moved to xmm1[0], then added to xmm0[0]
    movhlps %xmm0, %xmm1
    addsd %xmm1, %xmm0
    
    vzeroupper
    
    # Handle remaining elements (n % 4)
    and $3, %rdi
    jz .done
    
.scalar_loop:
    movsd (%rsi), %xmm1     # Load x[i]
    mulsd (%rdx), %xmm1     # Multiply by y[i]
    addsd %xmm1, %xmm0      # Add to accumulator
    
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .scalar_loop
    
.done:
    ret
