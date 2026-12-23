    .text
    .globl scal
    .type scal, @function
scal:
    # Arguments:
    # rdi = long n
    # xmm0 = double a
    # rsi = double *x
    
    # Broadcast 'a' to all elements of ymm0
    vbroadcastsd ymm0, xmm0

    # Check if n is less than 4 (size of vector)
    cmp rdi, 4
    jl .process_scalars

.process_vectors:
    # Process 4 doubles at a time using 256-bit registers
    vmulpd ymm1, ymm0, [rsi]
    vmovupd [rsi], ymm1
    
    # Advance pointer and decrement counter
    add rsi, 32
    sub rdi, 4
    
    # Check if there are at least 4 elements remaining
    cmp rdi, 4
    jge .process_vectors

    # Clean up vector registers to avoid performance penalties
    vzeroupper
    
    # If n is 0, we are done
    test rdi, rdi
    jz .done

.process_scalars:
    # Process remaining elements (1, 2, or 3) using SSE2
    mulsd xmm0, [rsi]
    movsd [rsi], xmm0
    
    # Advance pointer and decrement counter
    add rsi, 8
    dec rdi
    
    # Loop if elements remain
    jnz .process_scalars

.done:
    ret
    .size scal, .-scal
