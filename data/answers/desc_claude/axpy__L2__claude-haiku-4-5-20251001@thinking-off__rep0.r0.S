.globl axpy
.text

axpy:
    # Arguments (System V calling convention):
    # rdi = n (number of elements)
    # xmm0 = a (scalar double)
    # rsi = x (pointer to input vector)
    # rdx = y (pointer to output vector)
    
    # Handle edge case where n <= 0
    cmp $0, %rdi
    jle .L_end
    
    # Broadcast scalar a to all lanes of a 256-bit register
    # xmm0 contains a as a double
    vbroadcastsd %xmm0, %ymm0
    
    # Initialize counter
    xor %rcx, %rcx
    
    # Calculate number of iterations needed for 4 doubles per iteration (32 bytes)
    mov %rdi, %r8
    shr $2, %r8          # r8 = n / 4
    
.L_loop_avx2:
    cmp $0, %r8
    je .L_remainder
    
    # Load 4 doubles from x (32 bytes)
    vmovupd (%rsi, %rcx, 8), %ymm1
    
    # Load 4 doubles from y (32 bytes)
    vmovupd (%rdx, %rcx, 8), %ymm2
    
    # Compute: ymm2 = a * ymm1 + ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    
    # Store result back to y
    vmovupd %ymm2, (%rdx, %rcx, 8)
    
    # Increment counter by 4 elements
    add $4, %rcx
    
    # Decrement loop counter
    dec %r8
    jne .L_loop_avx2
    
.L_remainder:
    # Handle remaining elements (0-3)
    # rcx now contains the number of elements processed
    # rdi still contains n
    
    mov %rdi, %r8
    and $3, %r8          # r8 = n % 4
    
    cmp $0, %r8
    je .L_end
    
.L_loop_scalar:
    # Process remaining elements one at a time using SSE2
    movsd (%rsi, %rcx, 8), %xmm1    # Load x[rcx]
    movsd (%rdx, %rcx, 8), %xmm2    # Load y[rcx]
    
    mulsd %xmm0, %xmm1              # xmm1 = a * x[rcx]
    addsd %xmm1, %xmm2              # xmm2 = a * x[rcx] + y[rcx]
    
    movsd %xmm2, (%rdx, %rcx, 8)    # Store to y[rcx]
    
    inc %rcx
    dec %r8
    jne .L_loop_scalar
    
.L_end:
    # Clear upper 128 bits of YMM registers to avoid penalty on context switches
    vzeroupper
    ret
