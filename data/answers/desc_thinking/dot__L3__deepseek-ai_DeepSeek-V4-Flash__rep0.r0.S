    .text
    .globl dot
    .type dot, @function

# double dot(long n, const double *x, const double *y)
# Arguments:
#   rdi = n (long)
#   rsi = x (double*)
#   rdx = y (double*)
# Returns:
#   xmm0 = result (double)

dot:
    # Check for small n (less than 4 elements)
    cmp     $4, %rdi
    jl      .Lscalar_loop

    # Vectorized path using AVX2 (process 4 doubles at a time)
    vxorpd  %ymm0, %ymm0, %ymm0       # Accumulator = 0.0
    xor     %eax, %eax                 # i = 0

    # Main loop: process 4 elements per iteration
    .p2align 4
.Lvector_loop:
    # Check if we have at least 4 more elements
    cmp     $4, %rdi
    jl      .Lvector_done
    
    vmovupd (%rsi,%rax,8), %ymm1      # Load 4 doubles from x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2      # Load 4 doubles from y[i..i+3]
    vmulpd  %ymm2, %ymm1, %ymm1       # Multiply element-wise
    vaddpd  %ymm1, %ymm0, %ymm0       # Accumulate
    
    add     $4, %rax                   # i += 4
    sub     $4, %rdi                   # n -= 4
    jmp     .Lvector_loop

.Lvector_done:
    # Horizontal sum of the 4 accumulators
    vextractf128 $1, %ymm0, %xmm1     # Extract upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0      # Add lower and upper halves
    
    # Now sum the 2 remaining elements in xmm0
    vmovhlps %xmm0, %xmm0, %xmm1     # Move high 64 bits to low
    vaddsd  %xmm1, %xmm0, %xmm0      # Add the two halves
    
    # Check if we have any remaining scalar elements
    test    %rdi, %rdi
    jz      .Ldone

    # Handle remaining elements (0-3)
.Lscalar_loop:
    movsd   (%rsi,%rax,8), %xmm1      # Load x[i]
    mulsd   (%rdx,%rax,8), %xmm1      # Multiply by y[i]
    addsd   %xmm1, %xmm0              # Accumulate in double precision
    inc     %rax                       # i++
    dec     %rdi                       # n--
    jnz     .Lscalar_loop
    jmp     .Ldone

# Handle the case where n < 4 from the start
.Lscalar_only:
    xorpd   %xmm0, %xmm0              # result = 0.0
    xor     %eax, %eax                 # i = 0
    jmp     .Lscalar_loop

.Ldone:
    # Result is already in xmm0
    vzeroupper                          # Clear upper YMM state
    ret

    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
