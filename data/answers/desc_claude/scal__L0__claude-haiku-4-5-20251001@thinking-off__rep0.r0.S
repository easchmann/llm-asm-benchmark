.globl scal

.text
scal:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # xmm0 = a (scalar multiplier, double)
    # rsi = x (pointer to array of doubles)
    
    # Handle edge case: n <= 0
    cmp $0, %rdi
    jle .end
    
    # Check if we can use AVX2 (4 doubles at a time)
    # We'll use a simple approach: process 4 elements at a time with AVX2
    # when possible, then handle remainder with scalar operations
    
    # Broadcast scalar 'a' to all lanes
    # xmm0 already contains 'a' as a double
    # Create a 256-bit version with a broadcasted to all 4 double lanes
    vbroadcastsd %xmm0, %ymm0
    
    mov $0, %rax            # index counter
    mov %rdi, %rcx          # rcx = n
    
    # Process 4 doubles at a time (32 bytes)
    cmp $4, %rcx
    jl .scalar_loop
    
.avx2_loop:
    # Check if we have at least 4 elements remaining
    cmp $4, %rcx
    jl .scalar_loop
    
    # Load 4 doubles from x[i]
    vmovupd (%rsi, %rax, 8), %ymm1
    
    # Multiply by broadcasted scalar
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Store result back
    vmovupd %ymm1, (%rsi, %rax, 8)
    
    # Move to next 4 elements
    add $4, %rax
    sub $4, %rcx
    jmp .avx2_loop
    
.scalar_loop:
    # Process remaining elements one at a time
    cmp $0, %rcx
    jle .end
    
    # Load one double from x[i]
    movsd (%rsi, %rax, 8), %xmm1
    
    # Multiply by scalar
    mulsd %xmm0, %xmm1
    
    # Store result back
    movsd %xmm1, (%rsi, %rax, 8)
    
    # Move to next element
    add $1, %rax
    sub $1, %rcx
    jmp .scalar_loop
    
.end:
    # Cleanup: zero out upper 128 bits of ymm0 to avoid penalties
    vzeroupper
    ret
