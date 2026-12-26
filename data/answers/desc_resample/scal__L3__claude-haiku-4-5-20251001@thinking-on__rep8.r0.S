.globl scal
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar value)
    # rsi = x (pointer to array)
    
    test %rdi, %rdi
    jle .L_end
    
    # Broadcast scalar 'a' to all 4 lanes of a 256-bit register
    vbroadcastsd %xmm0, %ymm0
    
    mov %rdi, %rcx        # rcx = n
    mov %rsi, %rdx        # rdx = pointer to x
    
    # Calculate number of 4-element chunks
    shr $2, %rcx          # rcx = n / 4
    
    # Process 4 doubles at a time (32 bytes)
.L_loop_4:
    test %rcx, %rcx
    jz .L_remainder
    
    vmulpd (%rdx), %ymm0, %ymm1
    vmovupd %ymm1, (%rdx)
    
    add $32, %rdx
    dec %rcx
    jmp .L_loop_4
    
.L_remainder:
    # Handle remaining 0-3 elements
    mov %rdi, %rcx
    and $3, %rcx          # rcx = n % 4
    
    test %rcx, %rcx
    jz .L_end
    
.L_loop_1:
    movsd (%rdx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx)
    
    add $8, %rdx
    dec %rcx
    jmp .L_loop_1
    
.L_end:
    ret
