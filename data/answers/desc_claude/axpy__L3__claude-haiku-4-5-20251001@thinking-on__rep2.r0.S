.text
.globl axpy
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    
    # Check for edge case
    cmpq $0, %rdi
    jle .done
    
    # Broadcast scalar a to all lanes of ymm3
    vbroadcastsd %xmm0, %ymm3
    
    # Set up: rcx = counter, rax = index
    movq %rdi, %rcx
    xorq %rax, %rax
    
    # Process 4 doubles at a time
.loop:
    cmpq $4, %rcx
    jl .scalar_loop
    
    # Load 4 doubles from x and y
    vmovupd (%rsi, %rax, 8), %ymm1
    vmovupd (%rdx, %rax, 8), %ymm2
    
    # Compute y += a * x
    vmulpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    
    # Store back to y
    vmovupd %ymm2, (%rdx, %rax, 8)
    
    # Next iteration
    addq $4, %rax
    subq $4, %rcx
    jmp .loop
    
    # Process remaining 1-3 elements
.scalar_loop:
    cmpq $0, %rcx
    je .done
    
    # Load and compute single element
    movsd (%rsi, %rax, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rdx, %rax, 8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdx, %rax, 8)
    
    # Next iteration
    incq %rax
    decq %rcx
    jmp .scalar_loop
    
.done:
    vzeroupper
    ret
