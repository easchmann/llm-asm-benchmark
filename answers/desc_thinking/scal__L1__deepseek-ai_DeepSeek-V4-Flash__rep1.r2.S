.globl scal

scal:
    # Arguments: %rdi = n, %xmm0 = a, %rsi = x
    
    # Broadcast a to all 4 lanes of xmm2 (for SSE2, just 2 lanes)
    movsd %xmm0, %xmm2
    movlhps %xmm2, %xmm2
    
    # Check if we can process 2 at a time
    cmp $2, %rdi
    jl .Lscalar
    
.Lvector:
    # Process 2 doubles (16 bytes) at a time
    movupd (%rsi), %xmm3
    mulpd %xmm2, %xmm3
    movupd %xmm3, (%rsi)
    add $16, %rsi
    sub $2, %rdi
    
    # Check if still >= 2
    cmp $2, %rdi
    jge .Lvector
    
.Lscalar:
    # Handle remaining elements (0 or 1)
    test %rdi, %rdi
    jz .Ldone
    
    # Process 1 remaining element
    movsd (%rsi), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, (%rsi)
    
.Ldone:
    ret

.size scal, .-scal
