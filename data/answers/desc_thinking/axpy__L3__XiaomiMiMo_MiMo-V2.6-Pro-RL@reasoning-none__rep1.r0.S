    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Save callee-saved registers that we will use (rbx, r12) per SysV ABI? 
    # We will use rbx for the pointer. We must preserve it.
    pushq %rbx

    # Arguments:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double *)
    # rdx = y (double *)

    # Move 'a' into an XMM register that can be used as a scalar broadcast source
    # or for scalar operations. xmm0 is already 'a'.
    # We will broadcast 'a' to all lanes of a ymm register for AVX processing.
    vbroadcastsd %ymm0, %ymm15   # ymm15 = [a, a, a, a]

    # Move pointers to registers we can modify
    movq %rsi, %rdi      # rdi = x_ptr (we consume rdi (n) first)
    movq %rdx, %rsi      # rsi = y_ptr

    # Since n is at least 1, we check for AVX alignment/size blocks.
    # We can process 4 doubles at a time with AVX.
    # Max count for unrolled AVX loop (n >> 2):
    movq %rcx, %rax      # Wait, n is in rdi originally.
    # Let's correct register usage.
    # RDI = n
    # RSI = x
    # RDX = y
    
    movq %rdi, %rax      # count = n
    movq %rsi, %rdi      # rdi = x
    movq %rdx, %rsi      # rsi = y

    # Check if n >= 8 to use unrolled AVX loop
    cmpq $8, %rax
    jl .L_avx_loop_start

.L_avx_unrolled:
    # Process 8 doubles (2 * ymm) per iteration
    vmovupd (%rdi), %ymm2
    vmovupd 32(%rdi), %ymm3
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    
    vfmadd231pd %ymm2, %ymm15, %ymm4   # ymm4 = ymm2 * a + ymm4
    vfmadd231pd %ymm3, %ymm15, %ymm5   # ymm5 = ymm3 * a + ymm5
    
    vmovupd %ymm4, (%rsi)
    vmovupd %ymm5, 32(%rsi)
    
    addq $64, %rdi
    addq $64, %rsi
    subq $8, %rax
    
    cmpq $8, %rax
    jge .L_avx_unrolled

.L_avx_loop_start:
    # Process 4 doubles (1 * ymm) per iteration
    cmpq $4, %rax
    jl .L_cleanup_start

.L_avx_loop:
    vmovupd (%rdi), %ymm2
    vmovupd (%rsi), %ymm3
    vfmadd231pd %ymm2, %ymm15, %ymm3
    vmovupd %ymm3, (%rsi)
    
    addq $32, %rdi
    addq $32, %rsi
    subq $4, %rax
    
    cmpq $4, %rax
    jge .L_avx_loop

.L_cleanup_start:
    # Process remaining elements one by one using SSE2 scalar precision
    testq %rax, %rax
    jle .L_done

.L_scalar_loop:
    movsd (%rdi), %xmm2
    movsd (%rsi), %xmm3
    vfmadd231sd %xmm2, %xmm0, %xmm3  # xmm3 = xmm2 * a + xmm3
    movsd %xmm3, (%rsi)
    
    addq $8, %rdi
    addq $8, %rsi
    decq %rax
    jnz .L_scalar_loop

.L_done:
    vzeroupper  # Clean up AVX state
    popq %rbx
    ret
