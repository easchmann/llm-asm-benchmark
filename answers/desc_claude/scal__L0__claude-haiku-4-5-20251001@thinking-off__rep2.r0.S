.globl scal
.type scal, @function

scal:
    # Arguments (System V AMD64 ABI):
    # rdi = n (long, number of elements)
    # xmm0 = a (double, scalar multiplier)
    # rsi = x (pointer to double array)
    
    # Check if n <= 0
    cmp $0, %rdi
    jle .L_done
    
    # Check if n is small enough to not warrant vectorization
    cmp $4, %rdi
    jl .L_scalar_loop
    
    # Use AVX2 for vectorized operations (process 4 doubles at a time)
    # Broadcast scalar 'a' to all elements of a 256-bit register
    vbroadcastsd %xmm0, %ymm1
    
    # Process 4 elements at a time
    xor %rax, %rax              # Counter for 4-element chunks
    mov %rdi, %rcx              # rcx = n
    shr $2, %rcx                # rcx = n / 4
    
.L_avx_loop:
    cmp $0, %rcx
    jle .L_remainder
    
    # Load 4 doubles from x[i*4]
    vmovupd (%rsi, %rax, 8), %ymm2
    
    # Multiply by scalar 'a'
    vmulpd %ymm1, %ymm2, %ymm2
    
    # Store back
    vmovupd %ymm2, (%rsi, %rax, 8)
    
    # Move to next 4 elements
    add $4, %rax
    dec %rcx
    jmp .L_avx_loop
    
.L_remainder:
    # Handle remaining elements (0-3)
    mov %rdi, %rcx
    and $3, %rcx                # rcx = n % 4
    jz .L_done
    
    # Process remaining elements with scalar operations
    mov %rax, %rdx              # rdx = current index
    
.L_scalar_remainder:
    cmp $0, %rcx
    jle .L_done
    
    # Load x[rdx]
    movsd (%rsi, %rdx, 8), %xmm2
    
    # Multiply by 'a'
    mulsd %xmm0, %xmm2
    
    # Store back
    movsd %xmm2, (%rsi, %rdx, 8)
    
    # Move to next element
    inc %rdx
    dec %rcx
    jmp .L_scalar_remainder
    
.L_scalar_loop:
    # For small n, use scalar loop
    xor %rax, %rax              # Counter
    
.L_scalar_loop_iter:
    cmp %rdi, %rax
    jge .L_done
    
    # Load x[rax]
    movsd (%rsi, %rax, 8), %xmm1
    
    # Multiply by 'a'
    mulsd %xmm0, %xmm1
    
    # Store back
    movsd %xmm1, (%rsi, %rax, 8)
    
    # Move to next element
    inc %rax
    jmp .L_scalar_loop_iter
    
.L_done:
    # Clear upper half of ymm registers (required for clean state)
    vzeroupper
    ret
