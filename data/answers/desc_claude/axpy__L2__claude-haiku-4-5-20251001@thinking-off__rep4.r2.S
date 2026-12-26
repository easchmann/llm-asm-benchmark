.globl axpy

.text
.align 16

axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # rdi = n (number of elements)
    # xmm0 = a (scalar, as double)
    # rsi = x (pointer to input vector)
    # rdx = y (pointer to output vector)
    
    # Check if n <= 0
    test    %rdi, %rdi
    jle     .L_end
    
    # Broadcast scalar a to ymm1 for AVX2 operations
    vbroadcastsd %xmm0, %ymm1
    
    # We'll process vectors of 4 doubles at a time using AVX2
    # Each iteration: load 4 x[i], multiply by a, add to 4 y[i], store back
    
    xor     %rax, %rax              # Index counter
    
    # Check if we can do at least one AVX2 iteration (4 doubles = 32 bytes)
    cmp     $4, %rdi
    jl      .L_scalar_loop
    
.L_avx2_loop:
    # Process 4 doubles (32 bytes) per iteration
    # Load 4 elements from x
    vmovapd (%rsi, %rax, 8), %ymm2
    # Load 4 elements from y
    vmovapd (%rdx, %rax, 8), %ymm3
    # Multiply x by a: ymm4 = a * x
    vmulpd  %ymm1, %ymm2, %ymm4
    # Add y: ymm5 = a*x + y
    vaddpd  %ymm3, %ymm4, %ymm5
    # Store back to y
    vmovapd %ymm5, (%rdx, %rax, 8)
    
    # Increment counter by 4 (4 doubles processed)
    add     $4, %rax
    
    # Check if we can do another AVX2 iteration
    cmp     %rdi, %rax
    jl      .L_avx2_loop
    
    # Handle remaining elements (0-3)
.L_scalar_loop:
    # Check if there are remaining elements
    cmp     %rdi, %rax
    jge     .L_end
    
    # Process one double at a time
    movsd   (%rsi, %rax, 8), %xmm2
    movsd   (%rdx, %rax, 8), %xmm3
    mulsd   %xmm0, %xmm2            # xmm2 = a * x[i]
    addsd   %xmm3, %xmm2            # xmm2 = a*x[i] + y[i]
    movsd   %xmm2, (%rdx, %rax, 8)
    
    # Increment counter by 1
    inc     %rax
    
    jmp     .L_scalar_loop
    
.L_end:
    # Clear upper half of ymm registers to avoid state leakage
    vzeroupper
    ret
