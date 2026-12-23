.globl scal
scal:
    # Register usage:
    #   %rdi = n (long)
    #   %xmm0 = a (double)
    #   %rsi = x (pointer to double array)
    #   %rcx = loop counters
    #   %rax = temporary for remainder calculation

    # If n == 0, return immediately (though spec says n >= 1)
    testq %rdi, %rdi
    jz .Ldone

    # ---- Vector loop: process 4 doubles per iteration ----
    movq %rdi, %rax
    shrq $2, %rax          # rax = n / 4 (number of full vectors)
    testq %rax, %rax
    jz .Lremainder_setup

    # Broadcast scalar a into all 4 lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # Initialize vector loop counter
    movq %rax, %rcx

.Lvector_loop:
    # Load 4 doubles
    vmovupd (%rsi), %ymm2
    # Multiply by broadcast a
    vmulpd %ymm1, %ymm2, %ymm2
    # Store result back
    vmovupd %ymm2, (%rsi)
    # Advance pointer by 32 bytes
    addq $32, %rsi
    # Decrement counter and loop
    decq %rcx
    jnz .Lvector_loop

.Lremainder_setup:
    # Compute remainder = n % 4
    movq %rdi, %rax
    andq $3, %rax          # rax = n & 3
    testq %rax, %rax
    jz .Ldone

    # Scalar remainder loop
    movq %rax, %rcx

.Lscalar_loop:
    # Load one double
    movsd (%rsi), %xmm2
    # Multiply by a
    mulsd %xmm0, %xmm2
    # Store back
    movsd %xmm2, (%rsi)
    # Advance pointer by 8 bytes
    addq $8, %rsi
    # Decrement counter and loop
    decq %rcx
    jnz .Lscalar_loop

.Ldone:
    ret
