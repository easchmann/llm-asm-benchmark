.text
.globl scal
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar double)
    # rsi = x (pointer to array of doubles)
    
    # Early exit if n <= 0
    cmp $0, %rdi
    jle .Lend
    
    # Broadcast scalar 'a' to all lanes of ymm0 (creates [a, a, a, a])
    vbroadcastsd %xmm0, %ymm0
    
    # Check if we have at least 4 elements
    cmp $4, %rdi
    jl .Lremainder
    
    # Process 4 doubles at a time using AVX2
.Lloop4:
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm1
    
    # Multiply by scalar: ymm1 = ymm0 * ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Store result back to x
    vmovupd %ymm1, (%rsi)
    
    # Advance pointer by 32 bytes (4 * 8)
    add $32, %rsi
    
    # Decrement counter by 4
    sub $4, %rdi
    
    # Continue loop if n >= 4
    cmp $4, %rdi
    jge .Lloop4
    
.Lremainder:
    # Handle remaining 0-3 elements with scalar SSE2
    cmp $0, %rdi
    jle .Lend
    
.Lloop1:
    # Load 1 double
    movsd (%rsi), %xmm1
    
    # Multiply by scalar (uses lower 64 bits of xmm0)
    mulsd %xmm0, %xmm1
    
    # Store result back
    movsd %xmm1, (%rsi)
    
    # Advance pointer by 8 bytes
    add $8, %rsi
    
    # Decrement counter
    sub $1, %rdi
    
    # Continue loop if n > 0
    cmp $0, %rdi
    jg .Lloop1
    
.Lend:
    ret
