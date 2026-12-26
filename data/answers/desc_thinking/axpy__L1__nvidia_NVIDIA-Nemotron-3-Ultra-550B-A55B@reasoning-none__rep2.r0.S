.section .text
.balign 16
.globl axpy
.type axpy, @function
axpy:
    # Function prologue
    # rdi = n (long)
    # rsi = a (double) - passed in xmm0
    # rdx = x (const double*)
    # rcx = y (double*)
    
    testq %rdi, %rdi
    jle .Lreturn

    # Broadcast scalar 'a' from xmm0 to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Check if n >= 4 for vectorized loop
    cmpq $3, %rdi
    jl .Lscalar_loop

.Lvector_loop:
    # Load 4 doubles from x (unaligned)
    vmovupd (%rdx), %ymm1
    
    # Load 4 doubles from y (unaligned)
    vmovupd (%rcx), %ymm2
    
    # Compute a * x
    vmulpd %ymm1, %ymm0, %ymm1
    
    # Compute a * x + y
    vaddpd %ymm2, %ymm1, %ymm1
    
    # Store result to y (unaligned)
    vmovupd %ymm1, (%rcx)
    
    # Advance pointers by 4 * 8 = 32 bytes
    addq $32, %rdx
    addq $32, %rcx
    
    # Decrement n by 4
    subq $4, %rdi
    
    # Continue if n >= 4
    cmpq $3, %rdi
    jge .Lvector_loop

.Lscalar_loop:
    # Process remaining 0-3 elements
    testq %rdi, %rdi
    je .Lreturn
    
    # Use xmm0 which still holds 'a' in low 64 bits
.Lscalar_loop_body:
    vmovsd (%rdx), %xmm1      # Load x[i]
    vmulsd %xmm0, %xmm1, %xmm1 # a * x[i]
    vaddsd (%rcx), %xmm1, %xmm1 # + y[i]
    vmovsd %xmm1, (%rcx)       # Store y[i]
    
    addq $8, %rdx
    addq $8, %rcx
    decq %rdi
    jne .Lscalar_loop_body

.Lreturn:
    # Clear upper bits of YMM registers to avoid AVX-SSE transition penalties
    vzeroupper
    ret

.size axpy, .-axpy
