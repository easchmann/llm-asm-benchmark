    .text
    .globl scal
    .type scal, @function
scal:
    # Save registers (none needed, all caller-saved)
    
    # Check if n < 4
    movq    %rdi, %rcx          # rcx = n
    shrq    $2, %rcx            # rcx = n/4 (number of vector iterations)
    movq    %rdi, %rdx          # rdx = n
    andq    $3, %rdx            # rdx = n % 4 (remainder)
    
    # Broadcast scalar a to all 4 lanes of ymm1
    vbroadcastsd %xmm0, %ymm1   # ymm1 = [a, a, a, a]
    
    # If no vector iterations, skip to scalar
    testq   %rcx, %rcx
    jz      scalar_loop
    
vector_loop:
    # Load 4 elements
    vmovupd (%rsi), %ymm2
    # Multiply by a
    vmulpd  %ymm1, %ymm2, %ymm2
    # Store result
    vmovupd %ymm2, (%rsi)
    # Advance pointer by 32 bytes (4 doubles)
    addq    $32, %rsi
    # Decrement counter
    decl    %rcx
    jnz     vector_loop
    
scalar_loop:
    # Process remaining elements (0-3)
    testq   %rdx, %rdx
    jz      done
scalar_iter:
    # Load scalar double
    vmovsd  (%rsi), %xmm2
    # Multiply by a
    vmulsd  %xmm0, %xmm2, %xmm2
    # Store result
    vmovsd  %xmm2, (%rsi)
    # Advance pointer by 8 bytes
    addq    $8, %rsi
    # Decrement counter
    decl    %rdx
    jnz     scalar_iter
    
done:
    vzeroupper                  # Clear upper ymm bits (good practice)
    ret
    
    .size scal, .-scal
