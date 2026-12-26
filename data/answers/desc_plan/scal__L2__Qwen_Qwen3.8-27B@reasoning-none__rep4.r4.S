    .text
    .globl scal
    .type scal, @function

scal:
    # System V AMD64 ABI:
    #   %edi = n (long)
    #   %edx = a (double)
    #   %rcx = x (pointer to double array)

    # If n is 0, return immediately
    test %edi, %edi
    jle .Lend

    # Load scalar a from %edx into %xmm0
    movsd %edx, %xmm0

    # Broadcast scalar a to all 4 doubles in %ymm0
    # Syntax: vmovddup ymm destination, xmm source
    vmovddup %ymm0, %xmm0

    # Check if we can do at least one vector iteration (n >= 8)
    cmp $8, %edi
    jl  .Ltail

.Lvector_loop:
    # Process 8 doubles at a time
    vmovupd (%rcx), %ymm1       # Load 8 doubles from memory
    vmulpd  %ymm0, %ymm1, %ymm1 # Multiply by a (element-wise)
    vmovupd %ymm1, (%rcx)       # Store back to memory
    add $64, %rcx               # Advance pointer by 64 bytes (8 * 8)
    sub $8, %edi                # Decrement counter by 8
    cmp $8, %edi
    jge .Lvector_loop

.Ltail:
    # Handle remaining elements (0 to 7)
    # %edi contains the number of remaining elements
    # %rcx points to the next element to process
    # %xmm0 contains the scalar a
    # Use a simple scalar loop for the tail

.Lscalar_loop:
    test %edi, %edi
    jle .Lend

    vmovsd (%rcx), %xmm1        # Load 1 double
    vmulsd %xmm0, %xmm1, %xmm1  # Multiply by a
    vmovsd %xmm1, (%rcx)        # Store back
    add $8, %rcx                # Advance pointer by 8 bytes
    dec %edi                    # Decrement counter
    jmp .Lscalar_loop

.Lend:
    ret

    .size scal, .-scal
