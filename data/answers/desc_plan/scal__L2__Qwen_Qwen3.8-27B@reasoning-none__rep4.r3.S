    .text
    .globl scal
    .type scal, @function

scal:
    # System V AMD64 ABI:
    #   %edi  = n (long)
    #   %xmm0 = a (double)
    #   %rsi  = x (pointer to double array)

    # If n is 0, return immediately
    test %edi, %edi
    jle .Lend

    # Broadcast scalar a from %xmm0 to all 4 doubles in %ymm0
    # Syntax: vmovddup xmm/ymm destination, xmm source
    vmovddup %xmm0, %ymm0

    # Check if we can do at least one vector iteration (n >= 8)
    cmp $8, %edi
    jl  .Ltail

.Lvector_loop:
    # Process 8 doubles at a time
    vmovupd (%rsi), %ymm1       # Load 8 doubles from memory
    vmulpd  %ymm0, %ymm1, %ymm1 # Multiply by a (element-wise)
    vmovupd %ymm1, (%rsi)       # Store back to memory
    add $64, %rsi               # Advance pointer by 64 bytes (8 * 8)
    sub $8, %edi                # Decrement counter by 8
    cmp $8, %edi
    jge .Lvector_loop

.Ltail:
    # Handle remaining elements (0 to 7)
    # %edi contains the number of remaining elements
    # %rsi points to the next element to process
    # %xmm0 contains the scalar a
    # Use a simple scalar loop for the tail

.Lscalar_loop:
    test %edi, %edi
    jle .Lend

    vmovsd (%rsi), %xmm1        # Load 1 double
    vmulsd %xmm0, %xmm1, %xmm1  # Multiply by a
    vmovsd %xmm1, (%rsi)        # Store back
    add $8, %rsi                # Advance pointer by 8 bytes
    dec %edi                    # Decrement counter
    jmp .Lscalar_loop

.Lend:
    ret

    .size scal, .-scal
