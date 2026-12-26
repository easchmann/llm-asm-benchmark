.globl axpy
.section .text
axpy:
    # rdi = n (number of elements)
    # xmm0 = a (scalar, double precision)
    # rsi = x (pointer to x array)
    # rdx = y (pointer to y array)
    
    # Handle edge case: n <= 0
    cmp $0, %rdi
    jle .L_done
    
    # Check if we can use AVX2 (process 4 doubles at once)
    # Each iteration processes 4 elements
    mov %rdi, %rax
    shr $2, %rax        # rax = n / 4
    
    # Broadcast scalar 'a' to all lanes for AVX2
    vbroadcastsd %xmm0, %ymm0
    
    # Process 4 elements at a time with AVX2
    test %rax, %rax
    jz .L_remainder
    
.L_avx2_loop:
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm1
    
    # Load 4 doubles from y
    vmovupd (%rdx), %ymm2
    
    # Compute: ymm2 = a * ymm1 + ymm2
    vfmadd213pd %ymm2, %ymm0, %ymm1
    
    # Store result back to y
    vmovupd %ymm1, (%rdx)
    
    # Advance pointers by 4 elements (32 bytes for doubles)
    add $32, %rsi
    add $32, %rdx
    
    # Decrement loop counter
    dec %rax
    jnz .L_avx2_loop
    
.L_remainder:
    # Handle remaining elements (0-3)
    mov %rdi, %rax
    and $3, %rax        # rax = n % 4
    test %rax, %rax
    jz .L_done
    
.L_scalar_loop:
    # Load one double from x
    movsd (%rsi), %xmm1
    
    # Load one double from y
    movsd (%rdx), %xmm2
    
    # Compute: xmm2 = a * xmm1 + xmm2
    mulsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    
    # Store result back to y
    movsd %xmm1, (%rdx)
    
    # Advance pointers by 1 element (8 bytes for double)
    add $8, %rsi
    add $8, %rdx
    
    # Decrement remaining count
    dec %rax
    jnz .L_scalar_loop
    
.L_done:
    vzeroupper
    ret
