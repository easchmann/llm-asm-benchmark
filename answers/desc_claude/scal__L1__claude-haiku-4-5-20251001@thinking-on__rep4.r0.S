.globl scal
scal:
    // rdi = n (long)
    // xmm0 = a (double)
    // rdx = x (double*)
    
    // Handle n <= 0
    test %rdi, %rdi
    jle .L_done
    
    // Broadcast scalar a to ymm1
    vbroadcastsd %xmm0, %ymm1
    
    // Initialize loop counter
    xor %rcx, %rcx
    
.L_loop_avx2:
    // Calculate remaining elements
    mov %rdi, %rax
    sub %rcx, %rax
    
    // Process 4 doubles at a time
    cmp $4, %rax
    jl .L_remainder
    
    // Load, multiply, and store 4 doubles
    vmovupd (%rdx, %rcx, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx, %rcx, 8)
    
    add $4, %rcx
    jmp .L_loop_avx2
    
.L_remainder:
    // Process remaining 0-3 elements
    cmp %rcx, %rdi
    jle .L_done
    
    // Load, multiply, and store 1 double
    movsd (%rdx, %rcx, 8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rdx, %rcx, 8)
    
    inc %rcx
    jmp .L_remainder
    
.L_done:
    ret
