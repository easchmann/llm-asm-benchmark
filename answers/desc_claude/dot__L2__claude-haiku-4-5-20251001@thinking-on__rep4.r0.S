.globl dot
.text

dot:
    # rdi = n
    # rsi = x pointer
    # rdx = y pointer
    
    # Check if n < 4
    cmp $4, %rdi
    jl .Lscalar_begin
    
    # Use AVX for processing 4 doubles at a time
    mov %rdi, %rax
    shr $2, %rax            # rax = n / 4
    
    # Zero out ymm0 for accumulation
    vxorpd %ymm0, %ymm0, %ymm0
    
.Lavx_loop:
    # Load 4 doubles from x and y, multiply and accumulate
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    
    # Move to next 4 elements
    add $32, %rsi
    add $32, %rdx
    
    dec %rax
    jnz .Lavx_loop
    
    # Reduce ymm0 to xmm0 and sum all elements
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    movapd %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1
    addsd %xmm1, %xmm0
    
    # Handle remainder
    mov %rdi, %rax
    and $3, %rax
    jz .Ldone
    
    jmp .Lscalar_loop
    
.Lscalar_begin:
    xorpd %xmm0, %xmm0      # Initialize accumulator
    mov %rdi, %rax
    
.Lscalar_loop:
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
