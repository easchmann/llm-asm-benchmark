    .text
    .globl dot
    .type dot, @function

dot:
    # Arguments:
    # %rdi = n (long)
    # %rsi = x (const double*)
    # %rdx = y (const double*)

    vpxor %ymm0, %ymm0, %ymm0      # Initialize accumulator (4 lanes) to 0
    vpxor %ymm1, %ymm1, %ymm1      # Initialize accumulator (4 lanes) to 0

    cmpq $8, %rdi
    jl .L_scalar

.L_vector:
    vmovupd (%rsi), %ymm4          # Load 4 doubles from x
    vmovupd (%rsi, %rdi, 8), %ymm5 # Load 4 doubles from x + n (contiguous)
    
    vmovupd (%rdx), %ymm6          # Load 4 doubles from y
    vmovupd (%rdx, %rdi, 8), %ymm7 # Load 4 doubles from y + n

    vmulpd %ymm4, %ymm6, %ymm4     # ymm4 = x[0:4] * y[0:4]
    vmulpd %ymm5, %ymm7, %ymm5     # ymm5 = x[n:n+4] * y[n:n+4]

    vaddpd %ymm4, %ymm0, %ymm0     # Accumulate in ymm0
    vaddpd %ymm5, %ymm1, %ymm1     # Accumulate in ymm1

    addq $4, %rsi                  # Move x pointer forward by 4 elements
    addq $4, %rdx                  # Move y pointer forward by 4 elements
    subq $4, %rdi                  # Decrement remaining count

    cmpq $8, %rdi
    jge .L_vector                  # Loop while at least 8 elements remain

.L_scalar:
    # Add the two accumulator vectors together
    vaddpd %ymm1, %ymm0, %ymm0

    # Horizontal sum of ymm0
    # Extract upper 128 bits (128-255)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0 has sum of 4 halves

    # Horizontal add of remaining 2 pairs
    # Shuffle high half to low half and add
    vhaddpd %xmm0, %xmm0, %xmm0

    # At this point, both qwords in xmm0 contain the exact sum (sigma).
    
.L_rem:
    testq %rdi, %rdi
    jz .L_finish

    vaddsd (%rsi), %xmm0, %xmm0    # x[i]
    vaddsd (%rsi, %rdi, 8), %xmm0, %xmm0 # x[i] + x[i+n] (contiguous)
    
    vmovsd (%rdx), %xmm2           # y[i]
    vmovsd (%rdx, %rdi, 8), %xmm3  # y[i+n]
    vmulsd %xmm2, %xmm3, %xmm2     # y[i] * y[i+n]
    
    vmulsd (%rsi), %xmm2, %xmm2    # x[i] * y[i]
    vmulsd (%rsi, %rdi, 8), %xmm3, %xmm3 # x[i+n] * y[i+n]

    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    
    addq $1, %rsi
    addq $1, %rdx
    subq $1, %rdi
    jmp .L_rem

.L_finish:
    vzeroupper
    ret

    .size dot, .-dot
