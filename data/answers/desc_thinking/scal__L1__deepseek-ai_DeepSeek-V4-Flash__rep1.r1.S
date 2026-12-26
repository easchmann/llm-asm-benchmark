.globl scal

scal:
    # Save a in xmm8 (non-volatile) or use a loop approach
    # Since we can use SSE2, let's do a clean implementation
    
    # Check if n >= 2 for vectorized processing
    cmp $2, %rdi
    jl .Lscalar_loop
    
    # Broadcast a to both lanes of xmm2
    movsd %xmm1, %xmm2
    movlhps %xmm2, %xmm2
    
.Lvector_loop:
    # Process 2 doubles at a time (16 bytes)
    cmp $2, %rdi
    jl .Lscalar_loop
    
    movupd (%rdx), %xmm0
    mulpd %xmm2, %xmm0
    movupd %xmm0, (%rdx)
    
    add $16, %rdx
    sub $2, %rdi
    jmp .Lvector_loop
    
.Lscalar_loop:
    # Handle remaining elements (0 or 1)
    test %rdi, %rdi
    jz .Ldone
    
.Lscalar_each:
    movsd (%rdx), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rdx)
    add $8, %rdx
    dec %rdi
    jnz .Lscalar_each
    
.Ldone:
    ret

.size scal, .-scal
