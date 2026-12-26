    .section .text
    .globl scal
    .type scal, @function

scal:
    # rdi = n
    # xmm0 = a
    # rsi = x

    # Broadcast a to all 4 lanes of ymm1
    # Do this once before the loop since a doesn't change
    vbroadcastsd %xmm0, %ymm1

    # Vectorized loop: process 4 doubles at a time
    # Continue while n >= 4
    .Lvec_loop_check:
    cmpq $4, %rdi
    jl .Lscalar_loop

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
    cmpq $4, %rdi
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
