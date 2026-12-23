.globl scal

scal:
    # Arguments (System V AMD64 ABI):
    # rdi = n (long)
    # xmm0 = a (double)
    # rdx = x (double*)
    
    # Check if n > 0
    test %rdi, %rdi
    jle .done
    
    # Preserve 'a' in xmm1
    movsd %xmm0, %xmm1
    
    # Broadcast 'a' to ymm2 for SIMD operations (4 doubles)
    vbroadcastsd %xmm1, %ymm2
    
    # Initialize counter to 0
    xor %rcx, %rcx
    
.loop_avx:
    # Calculate remaining elements
    mov %rdi, %rax
    sub %rcx, %rax
    
    # Check if we have at least 4 elements remaining
    cmp $4, %rax
    jl .loop_scalar
    
    # Load 4 doubles from x[counter]
    vmovupd (%rdx, %rcx, 8), %ymm3
    
    # Multiply by 'a'
    vmulpd %ymm2, %ymm3, %ymm3
    
    # Store result back to x[counter]
    vmovupd %ymm3, (%rdx, %rcx, 8)
    
    # Increment counter by 4
    add $4, %rcx
    jmp .loop_avx
    
.loop_scalar:
    # Process remaining 1-3 elements
    cmp %rcx, %rdi
    jle .done
    
    # Load one double
    movsd (%rdx, %rcx, 8), %xmm3
    
    # Multiply by 'a'
    mulsd %xmm1, %xmm3
    
    # Store result back
    movsd %xmm3, (%rdx, %rcx, 8)
    
    # Increment counter
    inc %rcx
    jmp .loop_scalar
    
.done:
    ret
