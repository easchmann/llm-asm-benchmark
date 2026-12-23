.globl dot
dot:
    # rdi = n (number of elements)
    # rsi = x pointer
    # rdx = y pointer
    # Returns double in xmm0
    
    mov %rdi, %rax
    shr $2, %rax            # rax = n / 4
    test %rax, %rax
    jz .Lall_scalar
    
    vxorpd %ymm0, %ymm0, %ymm0
    
.Lvec_loop:
    # Load 4 doubles from x and y, multiply and accumulate
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $32, %rsi
    add $32, %rdx
    dec %rax
    jnz .Lvec_loop
    
    # Horizontal sum: reduce 4 values in ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1  # Extract upper 128 bits
    vaddpd %xmm0, %xmm1, %xmm0     # Add: xmm0 = [a+c, b+d]
    vhaddpd %xmm0, %xmm0, %xmm0    # Horizontal add: xmm0 = [a+c+b+d, ...]
    
    # Handle remaining 0-3 elements
    mov %rdi, %rax
    and $3, %rax
    jz .Ldone
    jmp .Lscalar_loop

.Lall_scalar:
    xorpd %xmm0, %xmm0
    mov %rdi, %rax
    
.Lscalar_loop:
    # Process remaining or all elements (if n < 4)
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jnz .Lscalar_loop

.Ldone:
    ret
