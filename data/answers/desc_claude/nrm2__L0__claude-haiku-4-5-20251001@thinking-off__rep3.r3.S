.section .text
.globl nrm2

# double nrm2(long n, const double *x)
# rdi = n (number of elements)
# rsi = x (pointer to array of doubles)
# Returns result in xmm0

nrm2:
    # Initialize sum to 0.0
    vxorpd  %xmm0, %xmm0, %xmm0      # xmm0 = 0.0 (scalar accumulator)
    vxorpd  %ymm1, %ymm1, %ymm1      # ymm1 = 0.0 (4 doubles for vectorized sum)
    
    mov     %rdi, %rax               # rax = n
    shr     $2, %rax                 # rax = n / 4
    jz      .scalar_loop             # if n < 4, go to scalar loop
    
    # Process 4 elements at a time (256-bit = 4 doubles)
.vector_loop:
    vmovupd (%rsi), %ymm2            # load 4 doubles from x
    add     $32, %rsi                # advance pointer by 4 * 8 bytes
    
    vmulpd  %ymm2, %ymm2, %ymm2      # square the values
    vaddpd  %ymm2, %ymm1, %ymm1      # add to accumulator
    
    dec     %rax
    jnz     .vector_loop
    
    # Sum the 4 accumulated values in ymm1
    # ymm1 = [a, b, c, d]
    vextractf128 $1, %ymm1, %xmm2    # xmm2 = [c, d]
    vaddpd  %xmm2, %xmm1, %xmm1      # xmm1 = [a+c, b+d]
    vmovapd %xmm1, %xmm2
    vshufpd $1, %xmm2, %xmm2, %xmm2  # xmm2 = [b+d, a+c]
    vaddpd  %xmm2, %xmm1, %xmm1      # xmm1 = [a+c+b+d, ...]
    
    # Move lower double to xmm0
    vmovapd %xmm1, %xmm0
    
    # Handle remaining elements (0-3)
.scalar_loop:
    and     $3, %rdi                 # rdi = n mod 4
    jz      .compute_sqrt
    
.scalar_loop_body:
    movsd   (%rsi), %xmm2            # load one double
    add     $8, %rsi                 # advance pointer
    
    mulsd   %xmm2, %xmm2             # square it
    addsd   %xmm2, %xmm0             # add to sum
    
    dec     %rdi
    jnz     .scalar_loop_body
    
.compute_sqrt:
    # Compute square root using SSE2
    sqrtsd  %xmm0, %xmm0
    ret
