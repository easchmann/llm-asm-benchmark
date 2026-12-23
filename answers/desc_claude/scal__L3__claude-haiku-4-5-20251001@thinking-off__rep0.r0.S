.globl scal

scal:
    # Arguments:
    # rdi = n (number of elements)
    # xmm0 = a (scalar multiplier, as double)
    # rsi = x (pointer to array of doubles)
    
    # Handle edge case: n <= 0
    test %rdi, %rdi
    jle .L_end
    
    # Broadcast scalar 'a' to all 4 double slots in ymm0
    vbroadcastsd %xmm0, %ymm0
    
    mov $0, %rax            # index = 0
    mov %rdi, %rcx          # rcx = n
    
.L_loop_avx2:
    # Process 4 doubles at a time if we have at least 4 remaining
    cmp $4, %rcx
    jl .L_scalar_loop
    
    # Load 4 doubles
    vmovupd (%rsi,%rax,8), %ymm1
    
    # Multiply by scalar
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Store result
    vmovupd %ymm1, (%rsi,%rax,8)
    
    add $4, %rax
    sub $4, %rcx
    
    jmp .L_loop_avx2
    
.L_scalar_loop:
    # Process remaining elements one at a time
    test %rcx, %rcx
    jle .L_end
    
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rax,8)
    
    add $1, %rax
    sub $1, %rcx
    
    jmp .L_scalar_loop
    
.L_end:
    vzeroupper
    ret
