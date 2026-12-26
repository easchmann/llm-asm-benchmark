.globl dot
dot:
    # rdi = n (number of elements)
    # rsi = x (pointer to x array)
    # rdx = y (pointer to y array)
    # Return value: xmm0 (scalar double)
    
    vxorpd %xmm0, %xmm0, %xmm0  # Initialize result to 0.0
    
    cmp $4, %rdi
    jl .process_one_at_a_time
    
    # Process 4 doubles at a time using AVX
    vxorpd %ymm0, %ymm0, %ymm0  # Initialize 256-bit accumulator
    
    mov %rdi, %rcx
    shr $2, %rcx                # rcx = n / 4
    
.loop_4:
    vmovupd (%rsi), %ymm1       # Load 4 doubles from x
    vmovupd (%rdx), %ymm2       # Load 4 doubles from y
    vmulpd %ymm1, %ymm2, %ymm1  # Elementwise multiply
    vaddpd %ymm0, %ymm1, %ymm0  # Accumulate sum
    
    add $32, %rsi               # Advance x pointer by 4 elements
    add $32, %rdx               # Advance y pointer by 4 elements
    
    dec %rcx
    jnz .loop_4
    
    # Reduce ymm0 [a, b, c, d] to scalar xmm0
    vextractf128 $1, %ymm0, %xmm1  # Extract upper 128 bits into xmm1
    vaddpd %xmm0, %xmm1, %xmm1     # Add: xmm1 = [a+c, b+d]
    vhaddpd %xmm1, %xmm1, %xmm0    # Horizontal add to xmm0
    
    # Process remaining elements (0 to 3)
    mov %rdi, %rcx
    and $3, %rcx                # rcx = n % 4
    test %rcx, %rcx
    jz .done
    
.process_remainder:
    movsd (%rsi), %xmm1         # Load 1 double from x
    movsd (%rdx), %xmm2         # Load 1 double from y
    mulsd %xmm2, %xmm1          # Multiply
    addsd %xmm1, %xmm0          # Add to result
    
    add $8, %rsi
    add $8, %rdx
    
    dec %rcx
    jnz .process_remainder
    
    jmp .done
    
.process_one_at_a_time:
    mov %rdi, %rcx              # rcx = n
    
.loop_single:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    
    dec %rcx
    jnz .loop_single
    
.done:
    ret
