    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Arguments:
    # rdi: n (long)
    # rsi: x (const double *)
    
    # Register usage:
    # ymm0, xmm0: accumulator (result)
    # ymm1, ymm2: temporary vector registers

    vpxor   %ymm0, %ymm0, %ymm0     # Zero out accumulator (ymm0)
    
    # n is at least 1 per requirements, but we handle n <= 0 safely
    testq   %rdi, %rdi              
    jle     .L_scalar               # Jump to scalar, which handles n <= 0 and sqrt

    # If n < 4, skip the vector loop
    cmpq    $4, %rdi                
    jl      .L_vector_done

.L_vector_loop:
    # Process 4 doubles at a time
    vmovupd (%rsi), %ymm1           # Load 4 doubles
    vmulpd  %ymm1, %ymm1, %ymm2     # ymm2 = x[i] * x[i]
    vaddpd  %ymm2, %ymm0, %ymm0     # ymm0 += x[i] * x[i]
    
    addq    $32, %rsi               # Advance pointer by 4 doubles (32 bytes)
    subq    $4, %rdi                # Decrement counter
    cmpq    $4, %rdi                # Check if we have 4 or more elements left
    jge     .L_vector_loop

.L_vector_done:
    # Horizontal sum of the 4 lanes in ymm0
    # We use extract/insert to sum the upper 128-bits into the lower 128-bits
    vextractf128 $1, %ymm0, %xmm1   # Extract upper 128 bits to xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # Sum Upper 128 + Lower 128 (xmm0)

    # Remaining count is in rdi, currently < 4
    # Fall through to scalar loop to handle remaining elements

.L_scalar:
    testq   %rdi, %rdi
    jle     .L_sqrts

.L_scalar_loop:
    movsd   (%rsi), %xmm1            # Load 1 double
    mulsd   %xmm1, %xmm1             # x[i] * x[i]
    addsd   %xmm1, %xmm0             # s += x[i] * x[i]
    
    addq    $8, %rsi                 # Advance pointer
    decq    %rdi                     # Decrement counter
    jne     .L_scalar_loop

.L_sqrts:
    vsqrtsd %xmm0, %xmm0, %xmm0     # Return sqrt(s)
    ret
