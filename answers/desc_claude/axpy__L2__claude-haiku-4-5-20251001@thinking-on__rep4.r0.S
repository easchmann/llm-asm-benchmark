.globl axpy
.text
axpy:
    # Arguments:
    # rdi = n (number of elements)
    # xmm0 = a (scalar)
    # rsi = x (pointer to input vector)
    # rdx = y (pointer to output vector, both input and output)
    
    # Check if n <= 0
    cmp $0, %rdi
    jle .axpy_done
    
    # Broadcast scalar 'a' to all 4 positions in ymm0
    vbroadcastsd %xmm0, %ymm0
    
    mov $0, %rax            # index = 0
    
.axpy_loop:
    cmp %rax, %rdi
    jle .axpy_done
    
    # Calculate remaining elements
    mov %rdi, %rcx
    sub %rax, %rcx          # rcx = n - index
    
    cmp $4, %rcx
    jl .axpy_scalar
    
    # Process 4 doubles at a time with AVX2
    vmovupd (%rsi, %rax, 8), %ymm1     # ymm1 = x[i:i+4]
    vmovupd (%rdx, %rax, 8), %ymm2     # ymm2 = y[i:i+4]
    vfmadd231pd %ymm1, %ymm0, %ymm2    # ymm2 = a*x + y
    vmovupd %ymm2, (%rdx, %rax, 8)     # store result
    
    add $4, %rax
    jmp .axpy_loop
    
.axpy_scalar:
    cmp %rax, %rdi
    jle .axpy_done
    
    # Process remaining elements one at a time
    movsd (%rsi, %rax, 8), %xmm1       # xmm1 = x[i]
    movsd (%rdx, %rax, 8), %xmm2       # xmm2 = y[i]
    mulsd %xmm0, %xmm1                 # xmm1 = a * x[i]
    addsd %xmm2, %xmm1                 # xmm1 = a*x[i] + y[i]
    movsd %xmm1, (%rdx, %rax, 8)       # y[i] = result
    
    inc %rax
    jmp .axpy_scalar
    
.axpy_done:
    vzeroupper
    ret
