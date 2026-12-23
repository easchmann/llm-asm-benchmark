.globl scal

scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar double)
    # rdx = x (pointer to array of doubles)
    
    test %rdi, %rdi
    jle .Ldone
    
    xor %rax, %rax      # Initialize index to 0
    
    cmp $4, %rdi        # Check if n >= 4
    jl .Lscalar_loop    # If not, skip to scalar loop
    
    # Vectorized loop for n >= 4
    vbroadcastsd %xmm0, %ymm0  # Broadcast a to all 4 doubles in ymm0
    
    mov %rdi, %rcx
    shr $2, %rcx        # rcx = n / 4 (number of complete 4-element blocks)
    
.Lavx_loop:
    test %rcx, %rcx
    jz .Lremaining
    
    vmovupd (%rdx, %rax, 8), %ymm1    # Load 4 doubles
    vmulpd %ymm0, %ymm1, %ymm1        # Multiply by a
    vmovupd %ymm1, (%rdx, %rax, 8)    # Store 4 doubles
    
    add $4, %rax        # Next 4 elements
    dec %rcx
    jmp .Lavx_loop
    
.Lremaining:
    and $3, %rdi        # rdi = n % 4 (remaining elements)
    jz .Ldone
    
    # Scalar loop for remaining elements
.Lscalar_loop:
    test %rdi, %rdi
    jz .Ldone
    
    movsd (%rdx, %rax, 8), %xmm1   # Load 1 double
    mulsd %xmm0, %xmm1             # Multiply by a
    movsd %xmm1, (%rdx, %rax, 8)   # Store 1 double
    
    inc %rax
    dec %rdi
    jmp .Lscalar_loop
    
.Ldone:
    ret
