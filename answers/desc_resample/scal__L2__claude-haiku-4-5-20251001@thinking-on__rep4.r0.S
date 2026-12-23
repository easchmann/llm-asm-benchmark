.globl scal
.type scal, @function
scal:
    # Arguments:
    # rdi = n (number of elements)
    # xmm0 = a (scalar double)
    # rsi = x (pointer to array)
    
    test %rdi, %rdi
    jle .Lend
    
    mov %rdi, %rcx
    mov %rsi, %rax
    
    cmp $4, %rcx
    jl .Lscalar
    
    # Use AVX2 vectorization for 4 doubles at a time
    vbroadcastsd %xmm0, %ymm1
    
.Lvec:
    cmp $4, %rcx
    jl .Lvec_done
    
    vmovupd (%rax), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    
    add $32, %rax
    sub $4, %rcx
    jmp .Lvec
    
.Lvec_done:
    vzeroupper
    
    # Handle remaining elements with scalar loop
.Lscalar:
    test %rcx, %rcx
    jz .Lend
    
.Lscalar_loop:
    movsd (%rax), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rax)
    
    add $8, %rax
    dec %rcx
    jnz .Lscalar_loop
    
.Lend:
    ret
