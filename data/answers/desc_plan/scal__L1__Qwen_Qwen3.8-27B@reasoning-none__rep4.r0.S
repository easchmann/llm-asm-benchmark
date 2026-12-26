    .section .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n
    # xmm0 = a
    # rsi = x

    # Vectorized loop: process 4 doubles at a time
    # Use a counter for the main vector loop
    # We'll use rdi as the count, but we need to be careful since we modify it
    # Let's use r8 as a loop counter for clarity, or just use rdi directly

    # Actually, let's stick with rdi for count and rsi for pointer
    
    # Check if we have at least 4 elements for AVX processing
    .Lvec_loop_check:
    cmp $4, %rdi
    jl .Lscalar_loop  # If n < 4, jump to scalar loop

    # Broadcast a to all 4 lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    .Lvec_loop:
    # Load 4 doubles
    vmovupd (%rsi), %ymm0
    # Multiply
    vmulpd %ymm1, %ymm0, %ymm0
    # Store back
    vmovupd %ymm0, (%rsi)
    # Update pointers and counters
    addq $32, %rsi      # 4 * 8 bytes
    subq $4, %rdi

    # Check if we can continue with vector processing
    cmp $4, %rdi
    jge .Lvec_loop

    .Lscalar_loop:
    # Process remaining elements one by one
    testq %rdi, %rdi
    je .Ldone

    .Lscalar_loop_body:
    # Load one double
    vmovsd (%rsi), %xmm1
    # Multiply
    vmulsd %xmm0, %xmm1, %xmm1
    # Store back
    vmovsd %xmm1, (%rsi)
    # Update pointer and counter
    addq $8, %rsi
    subq $1, %rdi

    testq %rdi, %rdi
    jne .Lscalar_loop_body

    .Ldone:
    ret

    .size scal, .-scal
