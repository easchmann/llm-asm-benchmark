.globl axpy

axpy:
    # Arguments (System V x86-64 ABI):
    # rdi = n (long, number of elements)
    # xmm0 = a (double, scalar multiplier)
    # rsi = x (const double*, input array)
    # rdx = y (double*, output array, both input and output)
    
    # Compute y[i] = a * x[i] + y[i] for i = 0..n-1
    
    # Early exit if n <= 0
    cmp $0, %rdi
    jle .done
    
    # Broadcast scalar 'a' to all 4 doubles in ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Initialize loop counter (element index)
    xor %rax, %rax
    
.loop_avx2:
    # Calculate remaining elements: rcx = n - current_index
    mov %rdi, %rcx
    sub %rax, %rcx
    
    # Check if we have at least 4 elements left
    cmp $4, %rcx
    jl .loop_scalar
    
    # Load 4 doubles from x array
    vmovupd (%rsi, %rax, 8), %ymm1
    
    # Load 4 doubles from y array
    vmovupd (%rdx, %rax, 8), %ymm2
    
    # Fused multiply-add: ymm2 = ymm2 + ymm0 * ymm1
    # This computes: y[i:i+3] = a * x[i:i+3] + y[i:i+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2
    
    # Store result back to y array
    vmovupd %ymm2, (%rdx, %rax, 8)
    
    # Move to next 4 elements
    add $4, %rax
    jmp .loop_avx2
    
.loop_scalar:
    # Handle remaining 0-3 elements one at a time
    cmp %rax, %rdi
    jle .done
    
    # Load one double from x[i]
    movsd (%rsi, %rax, 8), %xmm1
    
    # Load one double from y[i]
    movsd (%rdx, %rax, 8), %xmm2
    
    # Compute a * x[i]
    mulsd %xmm0, %xmm1
    
    # Compute a * x[i] + y[i]
    addsd %xmm2, %xmm1
    
    # Store result to y[i]
    movsd %xmm1, (%rdx, %rax, 8)
    
    # Move to next element
    add $1, %rax
    jmp .loop_scalar
    
.done:
    ret
