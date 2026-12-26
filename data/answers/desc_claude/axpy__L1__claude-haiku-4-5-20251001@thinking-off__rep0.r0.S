.globl axpy

.text
axpy:
    # rdi = n
    # xmm0 = a
    # rsi = x
    # rdx = y
    
    # Check if n <= 0
    cmp $0, %rdi
    jle .L_done
    
    # Use AVX2 if possible for better performance
    # Process 4 doubles at a time (256-bit / 64-bit = 4 elements)
    
    mov %rdi, %rcx          # rcx = n
    xor %r8, %r8            # r8 = i = 0
    
    # Broadcast scalar a to all lanes of xmm0
    # xmm0 already contains the scalar double a
    
.L_loop_avx2:
    # Check if we have at least 4 elements left
    lea (%r8, $4), %r9
    cmp %r9, %rcx
    jl .L_cleanup
    
    # Load 4 elements from x
    vmovupd (%rsi, %r8, 8), %ymm1
    
    # Load 4 elements from y
    vmovupd (%rdx, %r8, 8), %ymm2
    
    # Broadcast a to ymm0
    vbroadcastsd %xmm0, %ymm3
    
    # Multiply x[i:i+4] by a
    vmulpd %ymm3, %ymm1, %ymm1
    
    # Add y[i:i+4]
    vaddpd %ymm2, %ymm1, %ymm1
    
    # Store result back to y
    vmovupd %ymm1, (%rdx, %r8, 8)
    
    # Move to next 4 elements
    add $4, %r8
    jmp .L_loop_avx2
    
.L_cleanup:
    # Process remaining elements one at a time
    cmp %r8, %rcx
    jle .L_done
    
.L_loop_scalar:
    # Load x[i]
    movsd (%rsi, %r8, 8), %xmm1
    
    # Load y[i]
    movsd (%rdx, %r8, 8), %xmm2
    
    # Multiply x[i] by a
    mulsd %xmm0, %xmm1
    
    # Add y[i]
    addsd %xmm2, %xmm1
    
    # Store result to y[i]
    movsd %xmm1, (%rdx, %r8, 8)
    
    # Move to next element
    inc %r8
    cmp %r8, %rcx
    jg .L_loop_scalar
    
.L_done:
    vzeroupper              # Clear upper 128 bits of ymm registers
    ret
