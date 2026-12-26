    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Arguments:
    # rdi: n (long)
    # rsi: x (const double *)
    
    # Register usage:
    # xmm0: accumulator (result)
    # xmm1, xmm2: temporary vector registers

    xorps   %xmm0, %xmm0        # Zero out accumulator
    testq   %rdi, %rdi          # Check if n is 0 or negative (Requirement says n>=1, but good for safety)
    jle     .Ldone

    cmpq    $4, %rdi            # Check if n < 4
    jl      .L_scalar

.L_vector_loop:
    # Process 4 doubles at a time using AVX
    # vmovupd loads unaligned data safely
    vmovupd (%rsi), %ymm1       
    vmulpd  %ymm1, %ymm1, %ymm2 # ymm2 = x[i] * x[i]
    vaddpd  %ymm2, %ymm0, %ymm0 # ymm0 += x[i] * x[i]
    
    addq    $4, %rsi            # Advance pointer by 4 doubles
    subq    $4, %rdi            # Decrement counter
    cmpq    $4, %rdi            # Check if we have 4 or more elements left
    jge     .L_vector_loop

    # Horizontal sum of the 4 lanes in ymm0
    # We use extract/insert to sum the upper 128-bits into the lower 128-bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0 # Sum Upper 128 + Lower 128

    # Remaining count is now < 4
    # Fall through to scalar loop to handle remaining elements

.L_scalar:
    testq   %rdi, %rdi
    jle     .L_sqrts

.L_scalar_loop:
    movsd   (%rsi), %xmm1       # Load 1 double
    mulsd   %xmm1, %xmm1        # x[i] * x[i]
    addsd   %xmm1, %xmm0        # s += x[i] * x[i]
    
    addq    $8, %rsi            # Advance pointer
    decq    %rdi                # Decrement counter
    jne     .L_scalar_loop

.L_sqrts:
    vsqrtsd %xmm0, %xmm0, %xmm0 # Return sqrt(s)

.L_done:
    ret
