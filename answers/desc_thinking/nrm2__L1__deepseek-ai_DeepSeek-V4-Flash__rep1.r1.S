.globl nrm2
nrm2:
    // Function signature: double nrm2(long n, const double *x)
    // System V: n in %rdi, x in %rsi
    
    // Zero accumulator for sum of squares
    xorpd %xmm0, %xmm0          // %xmm0 will hold the scalar sum
    
    // Save original n and compute vector loop count
    movq %rdi, %r10             // save original n
    movq %rdi, %rax
    andq $3, %rax               // remainder n % 4
    shrq $2, %rdi               // n / 4 (number of full groups)
    
    // Test if we have at least 4 elements
    testq %rdi, %rdi
    jz .Lscalar_prep            // if no full groups, go to scalar
    
    // Vectorized loop for groups of 4
    vxorpd %ymm1, %ymm1, %ymm1  // ymm1 = 0.0 (accumulator for groups)
    xorl %ecx, %ecx              // index i = 0
    
.Lvector_loop:
    // Load 4 doubles from x + i*4
    vmovupd (%rsi,%rcx,8), %ymm2   // ymm2 = x[i..i+3]
    vmulpd %ymm2, %ymm2, %ymm2     // ymm2 = x^2 for each element
    vaddpd %ymm2, %ymm1, %ymm1     // accumulate
    addq $4, %rcx                  // i += 4
    decq %rdi
    jnz .Lvector_loop
    
    // Reduce ymm1 to a scalar sum in xmm0
    vextractf128 $1, %ymm1, %xmm2  // high 2 doubles to xmm2
    vaddpd %xmm1, %xmm2, %xmm1     // xmm1 = low2 + high2
    vhaddpd %xmm1, %xmm1, %xmm1    // horizontal add: xmm1[0] = xmm1[0]+xmm1[1]
    vmovsd %xmm1, %xmm0, %xmm0     // copy to xmm0 (scalar sum so far)
    
    // Handle remainder elements
    movq %rax, %rdi                // n_rem = n % 4
    testq %rdi, %rdi
    jz .Ldone_sum                  // if zero, we're done with sum
    
    // Scalar loop for remaining elements
    // We need to start at index %rcx (which is 4 * number_of_groups)
    xorl %eax, %eax                // loop counter for remainder
    
.Lscalar_loop:
    // Load x[%rcx + %rax]
    movsd (%rsi,%rcx,8), %xmm1     // load x[i]
    mulsd %xmm1, %xmm1             // square
    addsd %xmm1, %xmm0             // accumulate
    incq %rcx                      // increment index
    incq %rax                      // increment counter
    cmpq %rdi, %rax
    jl .Lscalar_loop
    
    jmp .Ldone_sum

.Lscalar_prep:
    // No vector groups, handle all elements scalar
    movq %r10, %rdi                // n_rem = original n
    xorl %ecx, %ecx                // index i = 0
    jmp .Lscalar_loop2

.Lscalar_loop2:
    movsd (%rsi,%rcx,8), %xmm1     // load x[i]
    mulsd %xmm1, %xmm1             // square
    addsd %xmm1, %xmm0             // accumulate
    incq %rcx
    cmpq %rdi, %rcx
    jl .Lscalar_loop2
    
.Ldone_sum:
    // Now xmm0 contains sum of squares
    sqrtsd %xmm0, %xmm0
    ret
