    .text
    .globl nrm2
    .type nrm2, @function

// double nrm2(long n, const double *x)
// n in %rdi, x in %rsi
// Returns sqrt(sum x[i]^2)

nrm2:
    // We will accumulate partial sums in 4 accumulators to use multiple execution ports.
    // Use ymm0-ymm3 for AVX2, with 4 doubles each.
    vxorpd %ymm0, %ymm0, %ymm0      // acc0 = 0
    vxorpd %ymm1, %ymm1, %ymm1      // acc1 = 0
    vxorpd %ymm2, %ymm2, %ymm2      // acc2 = 0
    vxorpd %ymm3, %ymm3, %ymm3      // acc3 = 0

    // Scalar variables for a potential small tail.
    // We'll handle tail separately.
    movq %rdi, %rax                 // copy n
    andq $3, %rax                   // n % 4 (number of scalar elements in tail)
    
    // Number of full vectors of 4 doubles each: n / 4
    shrq $2, %rdi                   // rdi = n / 4 (number of 4-element chunks)
    testq %rdi, %rdi
    jz .Ltail_only                  // if zero, go to scalar handling

    // Process 4-vector chunks: each chunk loads 4 ymm registers (16 doubles).
    // Unroll by 4 vectors per iteration to use 4 accumulators.
    xorl %ecx, %ecx                 // loop index = 0
.Lloop_outer:
    // Check if we have at least 4 vectors left? We'll do main loop exactly rdi/4 times.
    // We'll do 4 vectors per iteration. If rdi >= 4, process, else break to scalar.
    cmpq $4, %rdi
    jb .Lpartial_vectors            // less than 4 full vectors left

    // Process 4 vectors (16 doubles) in this iteration.
    vmovupd (%rsi,%rcx,8), %ymm4     // x[0..3]
    vmovupd 32(%rsi,%rcx,8), %ymm5   // x[4..7]
    vmovupd 64(%rsi,%rcx,8), %ymm6   // x[8..11]
    vmovupd 96(%rsi,%rcx,8), %ymm7   // x[12..15]
    
    vfmadd231pd %ymm4, %ymm4, %ymm0  // acc0 += x0^2
    vfmadd231pd %ymm5, %ymm5, %ymm1  // acc1 += x1^2
    vfmadd231pd %ymm6, %ymm6, %ymm2  // acc2 += x2^2
    vfmadd231pd %ymm7, %ymm7, %ymm3  // acc3 += x3^2

    addq $16, %rcx                   // advance 16 doubles
    subq $4, %rdi                    // consumed 4 vectors
    jmp .Lloop_outer

.Lpartial_vectors:
    // Now rdi is the number of remaining full vectors (0 to 3).
    // Use scalar loop to handle them, though we could also do vector with masking.
    // For simplicity, we'll just process them one vector at a time with scalar adds.
    testq %rdi, %rdi
    jz .Lafter_vectors

.Lone_vector:
    vmovupd (%rsi,%rcx,8), %ymm4
    vfmadd231pd %ymm4, %ymm4, %ymm0
    addq $4, %rcx
    decq %rdi
    jnz .Lone_vector

.Lafter_vectors:
    // Now we have processed all full vectors. We have tail in rax (0..3 scalars).
    // Combine the 4 vector accumulators into one.
    vaddpd %ymm1, %ymm0, %ymm0     // acc0 + acc1
    vaddpd %ymm3, %ymm2, %ymm2     // acc2 + acc3
    vaddpd %ymm2, %ymm0, %ymm0     // final vector sum in ymm0

    // Horizontal sum of the 4 doubles in ymm0.
    vhaddpd %ymm0, %ymm0, %ymm1    // ymm1 = [a0+a1, a2+a3, a0+a1, a2+a3]
    vperm2f128 $0x01, %ymm1, %ymm1, %ymm2 // ymm2 = high 128 bits of ymm1
    vaddpd %ymm2, %ymm1, %ymm0     // ymm0 = [sum, sum, sum, sum]
    vmovq %xmm0, %xmm1             // extract low double to xmm1 (but we can also use scalar)

    // Actually, we can use vzeroupper after finishing with ymm to avoid SSE transition.
    // But we'll just use scalar conversion later.
    vzeroupper

    // Now add the scalar tail elements.
    testq %rax, %rax
    jz .Ldone
    // pointer rsi + rcx*8 points to first tail element (since rcx already advanced)
.Lscalar_tail:
    movsd (%rsi,%rcx,8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    incq %rcx
    decq %rax
    jnz .Lscalar_tail

.Ldone:
    // Now xmm1 holds the sum of squares.
    sqrtsd %xmm1, %xmm0
    ret

.Ltail_only:
    // No full vectors, only scalars.
    // rax = n (original n, because rdi was divided, but rax already holds n%4)
    // Actually rax = n%4, but if n<4 then rax = n. So we can use rax as count.
    // But we also need to copy pointer index.
    xorl %ecx, %ecx
    vxorpd %xmm1, %xmm1, %xmm1    // sum = 0
    jmp .Lscalar_tail             // set up to loop

.size nrm2, .-nrm2
.section .note.GNU-stack,"",@progbits
