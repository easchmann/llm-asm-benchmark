.globl axpy
.text
axpy:
    # rdi = n
    # xmm0 = a
    # rsi = x
    # rdx = y
    
    # Handle n <= 0
    cmp $0, %rdi
    jle .L_end
    
    # Check if we can use AVX2 (process 4 doubles at a time)
    # We'll use a simple approach: process with AVX2 when possible,
    # then handle remainder with SSE2
    
    mov %rdi, %rcx          # rcx = n (loop counter for AVX2)
    shr $2, %rcx            # rcx = n / 4 (number of 4-double chunks)
    
    # Broadcast 'a' to all elements in a 256-bit register for AVX2
    # xmm0 already contains 'a' as a double
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [a, a, a, a]
    
    test %rcx, %rcx
    jz .L_remainder          # If no full chunks, go to remainder
    
.L_avx2_loop:
    # Load 4 doubles from x (32 bytes)
    vmovupd (%rsi), %ymm1
    # Load 4 doubles from y (32 bytes)
    vmovupd (%rdx), %ymm2
    
    # Compute: ymm2 = a * ymm1 + ymm2
    vfmadd213pd %ymm2, %ymm0, %ymm1
    
    # Store result back to y
    vmovupd %ymm1, (%rdx)
    
    # Move to next chunk
    add $32, %rsi           # x += 4 * sizeof(double)
    add $32, %rdx           # y += 4 * sizeof(double)
    
    dec %rcx
    jnz .L_avx2_loop
    
.L_remainder:
    # Handle remaining elements (0-3)
    mov %rdi, %rcx
    and $3, %rcx            # rcx = n % 4
    test %rcx, %rcx
    jz .L_end
    
.L_sse2_loop:
    # Load one double from x
    movsd (%rsi), %xmm1
    # Load one double from y
    movsd (%rdx), %xmm2
    
    # Compute: xmm2 = a * xmm1 + xmm2
    mulsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    
    # Store result back to y
    movsd %xmm1, (%rdx)
    
    # Move to next element
    add $8, %rsi            # x += sizeof(double)
    add $8, %rdx            # y += sizeof(double)
    
    dec %rcx
    jnz .L_sse2_loop
    
.L_end:
    ret
