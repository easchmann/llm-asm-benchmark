    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Check for n <= 0 and return early
    test    %rdi, %rdi
    jle     .Lreturn

    # Save original n for possible remainder calculation
    # rdi already holds n, use it as both total and remainder counter
    
    # Main vector loop: process 4 doubles at a time using AVX2
    # rsi = x pointer, rdx = y pointer, rdi = n
    # rcx will hold vector iteration count
    
    mov     %rdi, %rcx          # rcx = n
    shr     $2, %rcx            # rcx = n / 4 (number of 4-element groups)
    jz      .Lscalar_remainder  # if zero, skip vector loop
    
    # Broadcast scalar a into all 4 double lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0

.Lvector_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm1       # x[i..i+3]
    vmovupd (%rdx), %ymm2       # y[i..i+3]
    
    # Compute y[i..i+3] = a * x[i..i+3] + y[i..i+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2  # ymm2 = ymm2 + ymm0*ymm1 (i.e., y + a*x)
    
    # Store result back to y
    vmovupd %ymm2, (%rdx)
    
    # Advance pointers by 32 bytes (4 doubles)
    add     $32, %rsi
    add     $32, %rdx
    
    # Decrement vector loop counter
    dec     %rcx
    jnz     .Lvector_loop
    
    # Compute remainder = n - (n/4)*4 = n % 4 (using rdi which still holds n)
    # We've processed 4 * (n/4) elements, remainder is in rdi & 3
    and     $3, %rdi            # rdi = n % 4 (remainder count)
    jz      .Lreturn            # if zero, done

.Lscalar_remainder:
    # Scalar loop for remaining elements (max 3)
    # Use scalar AVX instructions for simplicity
    
.Lscalar_loop:
    # Load one double from x and y
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    
    # Compute y[i] = a * x[i] + y[i]
    vmulsd  %xmm0, %xmm1, %xmm1 # tmp = a * x[i]
    vaddsd  %xmm1, %xmm2, %xmm3 # result = tmp + y[i]
    vmovsd  %xmm3, (%rdx)       # store to y[i]
    
    # Advance pointers by 8 bytes
    add     $8, %rsi
    add     $8, %rdx
    
    # Decrement remainder counter
    dec     %rdi
    jnz     .Lscalar_loop

.Lreturn:
    # Restore original ymm0 if used (not necessary but good practice)
    # Since we used vzeroupper to avoid SSE/AVX transition penalty, do that
    vzeroupper
    ret

.size axpy, .-axpy
