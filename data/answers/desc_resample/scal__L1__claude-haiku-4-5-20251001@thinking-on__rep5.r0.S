.globl scal
scal:
    # Arguments (System V AMD64 ABI):
    # rdi = n (long) - number of elements
    # xmm0 = a (double) - scalar value
    # rsi = x (double*) - pointer to array
    
    # Early exit if n <= 0
    cmp $0, %rdi
    jle .done
    
    # Broadcast scalar 'a' to all 4 double slots in ymm1
    vbroadcastsd %xmm0, %ymm1
    
    # i = 0 (index counter)
    xor %rax, %rax
    
.loop_4x:
    # Calculate remaining elements: remaining = n - i
    mov %rdi, %r8
    sub %rax, %r8
    
    # If less than 4 remaining, go to single element loop
    cmp $4, %r8
    jl .loop_1x
    
    # Load 4 doubles: x[i], x[i+1], x[i+2], x[i+3]
    lea (%rsi, %rax, 8), %rcx
    vmovupd (%rcx), %ymm2
    
    # Multiply each by scalar 'a'
    vmulpd %ymm1, %ymm2, %ymm2
    
    # Store results back
    vmovupd %ymm2, (%rcx)
    
    # i += 4
    add $4, %rax
    
    # Continue loop
    jmp .loop_4x

.loop_1x:
    # Process remaining elements one at a time
    cmp %rax, %rdi
    jle .done
    
    # Load x[i]
    lea (%rsi, %rax, 8), %rcx
    movsd (%rcx), %xmm2
    
    # Multiply by scalar 'a'
    mulsd %xmm0, %xmm2
    
    # Store result back
    movsd %xmm2, (%rcx)
    
    # i++
    inc %rax
    
    # Continue loop
    jmp .loop_1x

.done:
    # Clear upper 128 bits of ymm registers
    vzeroupper
    ret
