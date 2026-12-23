.globl dot
.text

dot:
    # System V calling convention:
    # %rdi = n, %rsi = x, %rdx = y
    xorps %xmm0, %xmm0          # accumulator = 0.0
    
    # Check for small n (less than 8) - do scalar
    cmp $8, %rdi
    jl .Lscalar
    
    # Vectorized path with AVX2 (8 doubles at a time)
    vxorpd %ymm0, %ymm0, %ymm0  # vector accumulator = 0
    xor %eax, %eax               # loop index i = 0
    
.Lvector_loop:
    # Check if we have at least 8 elements left
    mov %rdi, %rcx
    sub %rax, %rcx
    cmp $8, %rcx
    jl .Lvector_done
    
    # Load 8 doubles from x and y
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    
    # Multiply and add
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $8, %rax
    jmp .Lvector_loop
    
.Lvector_done:
    # Reduce ymm0 to scalar: add lower 128, then combine
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $0b01, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0   # result in xmm0 low
    
    # Handle remaining elements
    mov %rdi, %rcx
    sub %rax, %rcx               # remaining count
    cmp $0, %rcx
    je .Ldone
    
    # Scalar tail
.Lscalar_tail:
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    dec %rcx
    jnz .Lscalar_tail
    jmp .Ldone
    
.Lscalar:
    # Scalar loop for small n
    xor %eax, %eax
.Lscalar_loop:
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    cmp %rdi, %rax
    jl .Lscalar_loop
    
.Ldone:
    vzeroupper                  # Clear upper YMM state (for AVX compatibility)
    ret
