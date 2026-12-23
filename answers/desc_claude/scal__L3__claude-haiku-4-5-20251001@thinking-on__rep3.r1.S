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
    
    # rcx will track which element we're at
    xor %rcx, %rcx
    
.L_loop_4:
    # Check if we have at least 4 elements left
    mov %rdi, %rax
    sub %rcx, %rax          # rax = n - rcx (remaining elements)
    cmp $4, %rax
    jl .L_remainder
    
    # Load 4 doubles starting at x[rcx]
    vmovupd (%rdx, %rcx, 8), %ymm1
    # Multiply by a (broadcasted in ymm0)
    vmulpd %ymm0, %ymm1, %ymm1
    # Store result back
    vmovupd %ymm1, (%rdx, %rcx, 8)
    
    add $4, %rcx
    jmp .L_loop_4
    
.L_remainder:
    # Process remaining elements one by one
.L_scalar_loop:
    cmp %rcx, %rdi
    jle .L_exit
    
    # Load x[rcx], multiply by a, store back
    movsd (%rdx, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx, %rcx, 8)
    
    inc %rcx
    jmp .L_scalar_loop
    
.L_exit:
    ret
