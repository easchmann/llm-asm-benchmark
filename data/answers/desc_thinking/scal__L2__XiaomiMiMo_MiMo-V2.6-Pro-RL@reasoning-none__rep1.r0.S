    .text
    .globl scal
    .type scal, @function
scal:
    # Arguments:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double*)
    
    # We use AVX2 (256-bit SIMD) to process 4 doubles at a time.
    
    # Broadcast scalar 'a' (in xmm0) to all 4 lanes of ymm0
    vbroadcastsd ymm0, xmm0

    # Check if we have at least 4 elements
    cmpq $4, %rdi
    jl .L_reminder_handler

.L_main_loop:
    # Load 4 doubles from x (unaligned)
    vmovupd ymm1, (%rsi)
    
    # Multiply x by a
    vmulpd ymm1, ymm1, ymm0
    
    # Store result back to x
    vmovupd (%rsi), ymm1
    
    # Advance pointer
    addq $32, %rsi
    
    # Decrement counter
    subq $4, %rdi
    
    # Loop while n >= 4
    cmpq $4, %rdi
    jge .L_main_loop

.L_reminder_handler:
    # Handle remaining elements. Scalar or SSE could be used,
    # but scalar is simplest for tail cleanup.
    
    # If n is 0, done
    testq %rdi, %rdi
    jle .L_done

    # Extract scalar 'a' back to xmm0 (broadcast of single value -> extract low lane)
    # We can also just multiply scalar
    vmovsd ymm0, %xmm0       # Move low 64 bits of ymm0 to xmm0, zero upper bits
    # Actually strictly, we need the original 'a'. Since ymm0 is filled with 'a', xmm0 is 'a'.
    
.L_scalar_loop:
    vmovsd (%rsi), %xmm1     # Load 1 double
    vmulsd %xmm1, %xmm0, %xmm1 # Multiply
    vmovsd %xmm1, (%rsi)     # Store 1 double
    
    addq $8, %rsi
    subq $1, %rdi
    
    jg .L_scalar_loop

.L_done:
    vzeroupper
    ret
