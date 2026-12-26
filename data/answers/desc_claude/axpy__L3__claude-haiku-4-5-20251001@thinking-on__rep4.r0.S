.globl axpy

axpy:
    # Arguments (System V x86-64 ABI):
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double *)
    # rdx = y (double *)
    
    # Early exit if n <= 0
    test %rdi, %rdi
    jle .L_done
    
    # Broadcast scalar a into all 4 double slots of ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Initialize element index
    xor %rcx, %rcx
    
    # Calculate number of 4-element chunks
    mov %rdi, %rax
    shr $2, %rax
    
    # Process 4-element chunks
    test %rax, %rax
    jz .L_remainder
    
.L_loop_4:
    # Load 4 elements from x and y
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmovupd (%rdx, %rcx, 8), %ymm2
    
    # Fused multiply-add: y += a * x
    vfmadd231pd %ymm1, %ymm0, %ymm2
    
    # Store result back to y
    vmovupd %ymm2, (%rdx, %rcx, 8)
    
    # Next 4 elements
    add $4, %rcx
    dec %rax
    jnz .L_loop_4
    
.L_remainder:
    # Handle remaining 0-3 elements
    mov %rdi, %rax
    and $3, %rax
    
    test %rax, %rax
    jz .L_done
    
.L_loop_1:
    # Load single element from x and y
    movsd (%rsi, %rcx, 8), %xmm1
    movsd (%rdx, %rcx, 8), %xmm2
    
    # Compute: y = y + a * x
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm2
    
    # Store result back to y
    movsd %xmm2, (%rdx, %rcx, 8)
    
    # Next element
    inc %rcx
    dec %rax
    jnz .L_loop_1
    
.L_done:
    # Clear upper 128 bits of YMM registers
    vzeroupper
    ret
