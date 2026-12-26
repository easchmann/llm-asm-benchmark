.globl dot
dot:
    # Arguments: rdi = n, rsi = x (pointer), rdx = y (pointer)
    # Return: xmm0 (double)
    
    test %rdi, %rdi
    jle .Lzero
    
    cmp $4, %rdi
    jl .Lscalar_all
    
    # Vector processing for n >= 4
    vxorpd %ymm0, %ymm0, %ymm0      # accumulator = 0
    mov %rdi, %rax
    shr $2, %rax                    # rax = n / 4 (number of 4-element chunks)
    xor %rcx, %rcx                  # rcx = index (in elements)
    
.Lvec_loop:
    cmp $0, %rax
    je .Lvec_end
    
    vmovupd (%rsi, %rcx, 8), %ymm1  # Load 4 doubles from x
    vmovupd (%rdx, %rcx, 8), %ymm2  # Load 4 doubles from y
    vmulpd %ymm1, %ymm2, %ymm1      # Multiply
    vaddpd %ymm1, %ymm0, %ymm0      # Accumulate
    
    add $4, %rcx
    sub $1, %rax
    jmp .Lvec_loop
    
.Lvec_end:
    # Horizontal sum of 4 elements in ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vhaddpd %xmm0, %xmm0, %xmm0
    
    # Process remaining elements (0 to 3)
    cmp %rcx, %rdi
    je .Ldone
    
.Lrem_loop:
    movsd (%rsi, %rcx, 8), %xmm1
    movsd (%rdx, %rcx, 8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    
    add $1, %rcx
    cmp %rcx, %rdi
    jg .Lrem_loop
    
    jmp .Ldone
    
.Lscalar_all:
    # Scalar processing for n < 4
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
    
.Lscalar_loop:
    cmp %rcx, %rdi
    jle .Ldone
    
    movsd (%rsi, %rcx, 8), %xmm1
    movsd (%rdx, %rcx, 8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    
    add $1, %rcx
    jmp .Lscalar_loop
    
.Lzero:
    xorpd %xmm0, %xmm0
    
.Ldone:
    vzeroupper
    ret
