.globl scal
scal:
    # Parameters (System V calling convention):
    # rdi = n (long, number of double elements)
    # xmm0 = a (double, scalar multiplier)
    # rdx = x (double*, pointer to array)
    
    # Exit if n <= 0
    cmp $0, %rdi
    jle .L_exit
    
    # Broadcast a to all four 64-bit elements of ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Calculate number of full 4-element (256-bit) chunks
    mov %rdi, %rax
    shr $2, %rax            # rax = n / 4
    
    # Process 4-element chunks with AVX2
    xor %rcx, %rcx          # rcx = chunk counter
    
.L_loop_4:
    cmp %rcx, %rax
    jle .L_remainder
    
    # Load 4 doubles (32 bytes) from x[rcx*4]
    vmovupd (%rdx, %rcx, 32), %ymm1
    # Multiply by a (broadcasted in ymm0)
    vmulpd %ymm0, %ymm1, %ymm1
    # Store result back
    vmovupd %ymm1, (%rdx, %rcx, 32)
    
    inc %rcx
    jmp .L_loop_4
    
.L_remainder:
    # Handle remaining 0-3 elements
    mov %rdi, %rax
    and $3, %rax            # rax = n % 4
    cmp $0, %rax
    je .L_exit
    
    # Calculate starting index for remainder elements
    mov %rdi, %rcx
    sub %rax, %rcx          # rcx = n - (n % 4)
    
    # Process remaining elements with scalar SSE2 operations
.L_scalar_loop:
    cmp $0, %rax
    je .L_exit
    
    # Load x[rcx], multiply by a, store back
    movsd (%rdx, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx, %rcx, 8)
    
    inc %rcx
    dec %rax
    jmp .L_scalar_loop
    
.L_exit:
    ret
