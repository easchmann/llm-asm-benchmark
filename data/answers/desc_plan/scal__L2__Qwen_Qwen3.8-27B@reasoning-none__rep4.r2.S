    .text
    .globl scal
    .type scal, @function

scal:
    # System V AMD64 ABI:
    #   %rdi = n
    #   %xmm0 = a
    #   %rsi = x

    # We will use:
    #   %rdi: loop counter (n)
    #   %rsi: pointer to current element
    #   %xmm0: scalar a (already loaded by caller into xmm0? No, passed in xmm0)
    #   %ymm0: broadcasted a for vector operations
    #   %ymm1: temporary for vector data
    #   %xmm1: temporary for scalar data

    # First, let's check if n is 0 (though problem says n>=1, good to be safe)
    cmp $0, %rdi
    je .Lend

    # We need to broadcast a from xmm0 to ymm0 for the vector loop.
    # However, we also need to keep the scalar a for the tail.
    # %xmm0 contains a.
    # Let's save %xmm0 somewhere? No, it's caller-saved but we don't need to preserve it.
    # But we need %xmm0 for the scalar part later.
    # So we'll use %xmm0 for scalar, and broadcast to %ymm0 for vector.
    
    # Broadcast a to ymm0
    # vmovddup %xmm0, %ymm0 is the standard way.
    vmovddup %xmm0, %ymm0

    # Check if we can do at least one vector iteration (n >= 8)
    cmp $8, %rdi
    jl  .Ltail

.Lvector_loop:
    # Process 8 doubles at a time
    vmovupd (%rsi), %ymm1       # Load 8 doubles from memory
    vmulpd  %ymm0, %ymm1, %ymm1 # Multiply by a (element-wise)
    vmovupd %ymm1, (%rsi)       # Store back to memory
    add $64, %rsi               # Advance pointer by 64 bytes (8 * 8)
    sub $8, %rdi                # Decrement counter by 8
    cmp $8, %rdi
    jge .Lvector_loop

.Ltail:
    # Handle remaining elements (0 to 7)
    # %rdi contains the number of remaining elements
    # %rsi points to the next element to process
    # %xmm0 contains the scalar a
    # Use a simple scalar loop for the tail

.Lscalar_loop:
    test %rdi, %rdi
    jle .Lend

    vmovsd (%rsi), %xmm1        # Load 1 double
    vmulsd %xmm0, %xmm1, %xmm1  # Multiply by a
    vmovsd %xmm1, (%rsi)        # Store back
    add $8, %rsi                # Advance pointer by 8 bytes
    dec %rdi                    # Decrement counter
    jmp .Lscalar_loop

.Lend:
    ret

    .size scal, .-scal
