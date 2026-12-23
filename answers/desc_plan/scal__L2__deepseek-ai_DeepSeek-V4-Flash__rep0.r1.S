.globl scal
.type scal, @function

scal:
    # rdi = n, xmm0 = a, rsi = x
    
    # Broadcast a into ymm1 for AVX operations
    # Store a to stack and broadcast from memory
    subq $8, %rsp
    movsd %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm1
    addq $8, %rsp
    
    # Compute q = n / 4 (number of full AVX chunks)
    movq %rdi, %rcx
    shrq $2, %rcx          # rcx = n >> 2 = n / 4
    
    # Loop over full AVX chunks (4 doubles each)
    testq %rcx, %rcx
    je .Lavx_done
    
    .Lavx_loop:
        vmovupd (%rsi), %ymm0
        vmulpd %ymm0, %ymm1, %ymm0
        vmovupd %ymm0, (%rsi)
        addq $32, %rsi
        decq %rcx
        jnz .Lavx_loop
    
    .Lavx_done:
    
    # Remainder = n % 4
    movq %rdi, %rax
    andq $3, %rax          # rax = n & 3 (remainder 0..3)
    
    # Handle SSE part if remainder >= 2
    cmpq $2, %rax
    jb .Lscalar_tail
    
    # Process 2 doubles with SSE
    # Need a in xmm1 (lower 128 bits of ymm1)
    # Use xmm1 which already has a broadcast (lower 128 bits)
    movupd (%rsi), %xmm2
    mulpd %xmm2, %xmm1     # xmm1 contains a in both lanes
    movupd %xmm2, (%rsi)
    addq $16, %rsi
    subq $2, %rax
    
    .Lscalar_tail:
    
    # Handle remaining scalar element if remainder == 1
    testq %rax, %rax
    je .Ldone
    
    movsd (%rsi), %xmm3
    mulsd %xmm3, %xmm0     # xmm0 still holds original a
    movsd %xmm3, (%rsi)
    
    .Ldone:
    vzeroupper             # clear upper bits of YMM registers
    ret
.size scal, .-scal
