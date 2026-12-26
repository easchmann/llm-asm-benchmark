    .text
    .globl dot
    .type dot, @function

# Arguments:
#   %rdi : long n
#   %rsi : const double *x
#   %rdx : const double *y
# Returns:
#   %xmm0 : double sum

dot:
    # Initialize accumulator to 0
    vxorpd %ymm0, %ymm0, %ymm0       # 256-bit accumulator (4 doubles)
    vxorpd %xmm1, %xmm1, %xmm1       # 128-bit accumulator (2 doubles) / cleanup
    
    movq %rdi, %rcx                  # Move n to rcx for decrementing
    
    # Check if we have at least 4 elements to process vectorized (AVX2)
    cmpq $4, %rcx
    jl .Lremainder                   # If n < 4, skip AVX loop

.Lavx_loop:
    vmovupd (%rsi), %ymm2            # Load 4 doubles from x
    vmulpd (%rdx), %ymm2, %ymm2      # Multiply by 4 doubles from y
    vaddpd %ymm2, %ymm0, %ymm0       # Accumulate
    
    addq $32, %rsi                   # Advance x pointer by 32 bytes
    addq $32, %rdx                   # Advance y pointer by 32 bytes
    subq $4, %rcx                    # Decrement n by 4
    
    cmpq $4, %rcx
    jge .Lavx_loop                   # Continue if remaining >= 4

.Lremainder:
    # Check if we have 2 or 3 elements left (SSE2)
    cmpq $2, %rcx
    jl .Lscalar_tail                 # If n < 2, handle scalar tail
    
    vmovupd (%rsi), %xmm2            # Load 2 doubles from x
    vmulpd (%rdx), %xmm2, %xmm2      # Multiply by 2 doubles from y
    vaddpd %xmm2, %xmm1, %xmm1       # Accumulate into xmm1
    
    addq $16, %rsi
    addq $16, %rdx
    subq $2, %rcx

.Lscalar_tail:
    # Check if 1 element remains
    testq %rcx, %rcx                 # Test if rcx == 0
    jz .Lreduce                      # If 0, we need to reduce accumulators
    
    vmovsd (%rsi), %xmm2             # Load 1 double from x
    vmulsd (%rdx), %xmm2, %xmm2      # Multiply by 1 double from y
    addsd %xmm2, %xmm1               # Accumulate into xmm1

.Lreduce:
    # Merge ymm0 (4 doubles) into xmm1 (2 doubles)
    vextractf128 $1, %ymm0, %xmm3    # Extract high 128 bits of ymm0 to xmm3
    vaddpd %xmm3, %xmm0, %xmm0       # Add high 128 to low 128 (xmm0 now has partial sums)
    
    vaddpd %xmm0, %xmm1, %xmm1       # Add AVX sums to SSE sums
    
    # Horizontal add to get final scalar
    vunpckhpd %xmm1, %xmm1, %xmm2    # Interleave high quadwords -> xmm2[0] = xmm1[1]
    vaddsd %xmm2, %xmm1, %xmm0       # xmm0 = sum
    
    vzeroupper
    ret

    .size dot, .-dot
