.text
.globl dot

dot:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    # rdx = y (pointer to double array)
    # Return value in xmm0 (double)

    xorpd %xmm0, %xmm0        # xmm0 = 0.0 (accumulator for result)
    
    # Check if n < 4, if so use scalar loop
    cmp $4, %rdi
    jl .scalar_loop_start
    
    # AVX2 vector loop - process 4 doubles at a time
    mov %rdi, %rax            # rax = n
    shr $2, %rax              # rax = n / 4 (number of 4-element chunks)
    
.vector_loop:
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm4     # ymm4 = [x[0], x[1], x[2], x[3]]
    # Load 4 doubles from y
    vmovupd (%rdx), %ymm5     # ymm5 = [y[0], y[1], y[2], y[3]]
    
    # Multiply and accumulate
    vmulpd %ymm4, %ymm5, %ymm6  # ymm6 = x[i] * y[i]
    vaddpd %ymm6, %ymm0, %ymm0  # ymm0 += ymm6
    
    # Move to next 4 elements
    add $32, %rsi             # x += 4 * sizeof(double)
    add $32, %rdx             # y += 4 * sizeof(double)
    
    dec %rax
    jnz .vector_loop
    
    # Horizontal sum of ymm0 (4 doubles -> 1 double)
    vhaddpd %ymm0, %ymm0, %ymm0  # [sum01, x2+x3, sum01, x2+x3]
    vhaddpd %ymm0, %ymm0, %ymm0  # [total, ?, total, ?]
    
    # Extract the result to xmm0
    vextractf128 $0, %ymm0, %xmm0
    
    # Handle remaining elements
    mov %rdi, %rax
    and $3, %rax              # rax = n % 4
    jz .done
    
.scalar_loop:
    # Process one double at a time
    movsd (%rsi), %xmm1       # xmm1 = x[i]
    movsd (%rdx), %xmm2       # xmm2 = y[i]
    mulsd %xmm2, %xmm1        # xmm1 = x[i] * y[i]
    addsd %xmm1, %xmm0        # xmm0 += xmm1
    
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jnz .scalar_loop
    jmp .done
    
.scalar_loop_start:
    mov %rdi, %rax            # rax = n
    
.scalar_loop_small:
    # Process one double at a time
    movsd (%rsi), %xmm1       # xmm1 = x[i]
    movsd (%rdx), %xmm2       # xmm2 = y[i]
    mulsd %xmm2, %xmm1        # xmm1 = x[i] * y[i]
    addsd %xmm1, %xmm0        # xmm0 += xmm1
    
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jnz .scalar_loop_small
    
.done:
    # vzeroupper to clear the upper 128 bits of ymm registers
    vzeroupper
    ret
