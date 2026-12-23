.globl scal
scal:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # xmm0 = a (scalar, double)
    # rsi = x (pointer to array of doubles)
    
    # Return if n <= 0
    test %rdi, %rdi
    jle .done
    
    # Broadcast the scalar a to all 4 doubles in ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Calculate number of 4-element chunks
    mov %rdi, %r8       # r8 = n
    xor %rcx, %rcx      # rcx = 0 (element index)
    shr $2, %r8         # r8 = n / 4
    
    # Process 4-element chunks with AVX2
    test %r8, %r8
    jz .handle_remainder
    
.avx2_loop:
    vmovupd (%rsi,%rcx,8), %ymm1  # Load 4 doubles: x[i:i+4]
    vmulpd %ymm0, %ymm1, %ymm1    # Multiply: ymm1 *= a
    vmovupd %ymm1, (%rsi,%rcx,8)  # Store 4 doubles back
    
    add $4, %rcx        # Move to next 4 elements
    dec %r8
    jnz .avx2_loop
    
    # Process remaining 0-3 elements with SSE2
.handle_remainder:
    and $3, %rdi        # rdi = n % 4
    jz .done
    
.remainder_loop:
    movsd (%rsi,%rcx,8), %xmm1  # Load 1 double: x[i]
    mulsd %xmm0, %xmm1          # Multiply: xmm1 *= a
    movsd %xmm1, (%rsi,%rcx,8)  # Store 1 double back
    
    inc %rcx
    dec %rdi
    jnz .remainder_loop
    
.done:
    vzeroupper          # Clear upper 128 bits of YMM registers
    ret
