.globl scal
.type scal, @function

.text
scal:
    # System V calling convention:
    # %rdi = n (long)
    # %xmm0 = a (double) 
    # %rdx = x (double*)
    
    # Handle n < 4 with scalar loop
    cmpq $4, %rdi
    jl  .Lscalar_loop
    
    # Vectorized AVX loop: process 4 doubles at a time
    vbroadcastsd %xmm0, %ymm1   # Broadcast a into all lanes of %ymm1
    
    xorq %rax, %rax   # i = 0
    
.Lvector_loop:
    # Process 4 elements
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq $4, %rax
    
    # Check if we can process more
    cmpq %rax, %rdi
    jg  .Lvector_loop  # if n > i, continue
    
    # We're done with vector part, check if all elements processed
    cmpq %rax, %rdi
    je  .Ldone
    
.Lscalar_loop:
    # Handle remaining elements (0-3)
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rdx,%rax,8)
    incq %rax
    cmpq %rax, %rdi
    jg  .Lscalar_loop
    
.Ldone:
    vzeroupper  # clear upper parts of ymm registers
    ret

.size scal, .-scal
