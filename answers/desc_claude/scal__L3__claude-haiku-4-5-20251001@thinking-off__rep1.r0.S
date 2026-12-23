.globl scal

.text
scal:
    # Arguments:
    # rdi = n (number of elements)
    # xmm0 = a (scalar double to multiply by)
    # rsi = x (pointer to array of doubles)
    
    # Check if n <= 0
    cmp $0, %rdi
    jle .done
    
    # Broadcast scalar 'a' to all elements of xmm0
    # xmm0 already contains the scalar value in its lower 64 bits
    
    # Process 4 elements at a time using AVX2 if possible
    mov %rdi, %rax          # rax = n
    shr $2, %rax            # rax = n / 4 (number of 4-element iterations)
    
    # If n >= 4, use AVX2 to process 4 doubles at once
    test %rax, %rax
    jz .process_remaining
    
    # Broadcast xmm0 (which contains 'a') to all 4 doubles in ymm0
    vbroadcastsd %xmm0, %ymm0
    
.loop_avx2:
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm1
    
    # Multiply by a
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Store result back to x
    vmovupd %ymm1, (%rsi)
    
    # Move to next 4 elements (4 * 8 bytes = 32 bytes)
    add $32, %rsi
    
    # Decrement counter
    dec %rax
    jnz .loop_avx2
    
.process_remaining:
    # Handle remaining elements (0, 1, 2, or 3)
    mov %rdi, %rax
    and $3, %rax            # rax = n % 4
    
    test %rax, %rax
    jz .done
    
    # Process remaining elements one by one
.loop_single:
    movsd (%rsi), %xmm1     # Load one double
    mulsd %xmm0, %xmm1      # Multiply by a
    movsd %xmm1, (%rsi)     # Store result
    
    add $8, %rsi            # Move to next element
    dec %rax
    jnz .loop_single
    
.done:
    ret
