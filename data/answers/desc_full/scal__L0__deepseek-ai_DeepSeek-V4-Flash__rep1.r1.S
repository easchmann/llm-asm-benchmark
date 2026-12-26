.globl scal
.type scal, @function

.text
scal:
    # Load vector size n into %rcx
    movq %rdi, %rcx
    
    # Handle n < 4 with scalar loop
    cmpq $4, %rcx
    jl  .Lscalar_loop
    
    # Vectorized AVX loop: process 4 doubles at a time
    vbroadcastsd %xmm0, %ymm1   # Broadcast a into all lanes of %ymm1
    
    # Use unaligned moves to avoid alignment complexity
    xorq %rax, %rax   # i = 0
    
.Lvector_loop:
    # Check if we have at least 4 elements left
    movq %rcx, %rsi
    subq %rax, %rsi
    cmpq $4, %rsi
    jl  .Lscalar_loop
    
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq $4, %rax
    jmp .Lvector_loop
    
.Lscalar_loop:
    # i = %rax (or 0 if entered fresh)
    cmpq %rax, %rcx
    je  .Ldone
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rdx,%rax,8)
    incq %rax
    jmp .Lscalar_loop
    
.Ldone:
    vzeroupper  # clear upper parts of ymm registers
    ret

.size scal, .-scal
