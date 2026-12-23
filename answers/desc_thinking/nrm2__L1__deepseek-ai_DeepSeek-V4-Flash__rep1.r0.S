.globl nrm2
nrm2:
    // The function signature: double nrm2(long n, const double *x)
    // System V: n in %rdi, x in %rsi
    // We'll use SSE2 for scalar sqrt at the end.

    // Zero accumulator for sum of squares
    xorpd %xmm0, %xmm0          // %xmm0 will hold the sum

    // Check if n is 0 (though the problem says n >= 1, but handle just in case)
    testq %rdi, %rdi
    jle .Ldone                   // if n <= 0, return 0.0

    // Determine vector processing width.
    // We have AVX2, so process 4 doubles at a time with ymm.
    // Since n is runtime, we'll do a scalar loop for simplicity
    // Or we could unroll, but we'll do vectorized for large n.

    // To use AVX2, we need to ensure alignment? Not strictly required.
    // We'll process 4 doubles (32 bytes) per iteration.

    movq %rdi, %rax              // copy n
    andq $3, %rax                // remainder n % 4
    shrq $2, %rdi                // n / 4 (number of full groups)

    // Test if we have at least 4 elements
    testq %rdi, %rdi
    jz .Lscalar_loop             // if no full groups, go to scalar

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

    // Now handle remainder elements (n % 4)
    movq %rax, %rdi                // n_rem = n % 4
    testq %rdi, %rdi
    jz .Ldone_vector_rem           // if zero, we're done with sum

.Lscalar_loop:
    // Scalar loop for remaining elements (or if n<4)
    // i is in %rcx (if vector done) or 0
    xorl %eax, %eax                // we'll use %rax as loop index

.Lscalar_loop_body:
    movsd (%rsi,%rax,8), %xmm1     // load x[i]
    mulsd %xmm1, %xmm1             // square
    addsd %xmm1, %xmm0             // accumulate
    incq %rax
    cmpq %rdi, %rax
    jl .Lscalar_loop_body

.Ldone_vector_rem:
    // Now xmm0 contains sum of squares
    // Compute sqrt
    sqrtsd %xmm0, %xmm0
    ret

.Ldone:
    // n <= 0 (shouldn't happen but safe)
    xorpd %xmm0, %xmm0
    ret
