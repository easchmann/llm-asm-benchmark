.text
.globl dot

dot:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # Returns double in xmm0
    
    xorpd %xmm0, %xmm0  # Initialize accumulator to 0.0
    test %rdi, %rdi     # Check if n <= 0
    jle .done
    
    # Check if we can use vectorization (n >= 4)
    cmp $4, %rdi
    jl .scalar_start
    
    # Vectorized loop for processing 4 doubles at a time
    xorpd %xmm1, %xmm1  # Vector accumulator
    mov %rdi, %rax      # rax = n
    shr $2, %rax        # rax = n / 4 (number of 4-element chunks)
    
.vector_loop:
    vmovupd (%rsi), %ymm2       # Load 4 doubles from x
    vmovupd (%rdx), %ymm3       # Load 4 doubles from y
    vmulpd %ymm3, %ymm2, %ymm2  # Multiply x * y
    vaddpd %ymm2, %ymm1, %ymm1  # Accumulate
    
    add $32, %rsi               # Move to next 4 doubles in x (4 * 8 bytes)
    add $32, %rdx               # Move to next 4 doubles in y
    
    dec %rax
    jnz .vector_loop
    
    # Horizontal reduction: sum the 4 doubles in ymm1
    vextractf128 $1, %ymm1, %xmm2  # Extract upper 128 bits to xmm2
    addpd %xmm2, %xmm1             # Add to lower 128 bits: xmm1 = [d0+d2, d1+d3]
    
    # Sum the two remaining doubles in xmm1
    movapd %xmm1, %xmm2         # Copy to xmm2
    unpckhpd %xmm2, %xmm2       # Rearrange: xmm2 = [d1+d3, d1+d3]
    addsd %xmm2, %xmm1         # Add: xmm1[0] = (d0+d2) + (d1+d3)
    
    movapd %xmm1, %xmm0        # Move result to return register
    
.scalar_start:
    # Handle remaining elements (n % 4)
    mov %rdi, %rax
    and $3, %rax        # rax = n % 4
    test %rax, %rax
    jz .done
    
.scalar_loop:
    movsd (%rsi), %xmm2  # Load x[i]
    movsd (%rdx), %xmm3  # Load y[i]
    mulsd %xmm3, %xmm2   # Multiply
    addsd %xmm2, %xmm0   # Accumulate
    
    add $8, %rsi         # Next element
    add $8, %rdx
    
    dec %rax
    jnz .scalar_loop
    
.done:
    vzeroupper           # Zero upper bits of YMM registers
    ret
