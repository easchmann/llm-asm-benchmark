.globl axpy
.type axpy, @function

# void axpy(long n, double a, const double *x, double *y)
# rdi = n
# xmm0 = a
# rsi = x
# rdx = y

axpy:
    # Handle n <= 0
    cmp $0, %rdi
    jle .L_done
    
    # Check if we can use AVX2 (process 4 doubles at a time)
    # We'll use a simple approach: process with AVX2 when possible
    mov %rdi, %rax        # rax = n
    cmp $4, %rax
    jl .L_scalar_loop
    
    # Broadcast scalar 'a' to all elements of ymm0
    # xmm0 already contains 'a'
    # We need to broadcast it to ymm0
    vbroadcastsd %xmm0, %ymm0
    
.L_avx2_loop:
    # Process 4 doubles at a time with AVX2
    cmp $4, %rax
    jl .L_scalar_remainder
    
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm1
    
    # Load 4 doubles from y
    vmovupd (%rdx), %ymm2
    
    # Compute: ymm2 = a * ymm1 + ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    
    # Store result back to y
    vmovupd %ymm2, (%rdx)
    
    # Advance pointers by 4 doubles (32 bytes)
    add $32, %rsi
    add $32, %rdx
    sub $4, %rax
    
    jmp .L_avx2_loop
    
.L_scalar_remainder:
    # Process remaining elements one at a time
    cmp $0, %rax
    jle .L_done
    
.L_scalar_loop:
    # Load one double from x
    movsd (%rsi), %xmm1
    
    # Load one double from y
    movsd (%rdx), %xmm2
    
    # Compute: xmm2 = a * xmm1 + xmm2
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm2
    
    # Store result back to y
    movsd %xmm2, (%rdx)
    
    # Advance pointers by 1 double (8 bytes)
    add $8, %rsi
    add $8, %rdx
    dec %rax
    
    jmp .L_scalar_loop
    
.L_done:
    ret

.size axpy, .-axpy
