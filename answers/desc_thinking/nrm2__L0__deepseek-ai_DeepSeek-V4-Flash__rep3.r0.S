.globl nrm2
.type nrm2, @function

nrm2:
    // n in rdi, x in rsi
    // Initialize accumulator vector(s)
    xorpd %xmm0, %xmm0          // will hold sum for scalar tail
    vxorpd %ymm1, %ymm1, %ymm1 // sum0 for AVX2-vectorized part (4 doubles)
    vxorpd %ymm2, %ymm2, %ymm2 // sum1 for AVX2-vectorized part (4 doubles)
    vxorpd %ymm3, %ymm3, %ymm3 // sum2 for AVX2-vectorized part (4 doubles)
    vxorpd %ymm4, %ymm4, %ymm4 // sum3 for AVX2-vectorized part (4 doubles)

    movq %rdi, %rcx            // copy n
    movq %rsi, %rax            // copy x pointer

    // Check if n >= 16 (for 4 AVX2 vectors)
    cmpq $16, %rcx
    jl .Lscalar_only

    // Align pointer to 32-byte boundary
    movq %rax, %rdx
    andq $31, %rdx             // offset from alignment
    je .Laligned_loop          // already aligned

    // Handle unaligned prefix (up to 7 elements)
    negq %rdx
    addq $32, %rdx
    shrq $3, %rdx              // number of unaligned elements = (32 - offset)/8
    movq %rdx, %r8             // r8 = prefix count
    subq %rdx, %rcx            // n -= prefix

.Lprefix:
    testq %r8, %r8
    jle .Lcheck_aligned_loop
    vmovsd (%rax), %xmm5
    vmulsd %xmm5, %xmm5, %xmm5
    vaddsd %xmm5, %xmm0, %xmm0
    addq $8, %rax
    decq %r8
    jmp .Lprefix

.Lcheck_aligned_loop:
    cmpq $16, %rcx
    jl .Lscalar_after_prefix

.Laligned_loop:
    // Process 16 doubles at once (4 AVX2 ymm registers)
    cmpq $16, %rcx
    jl .Lscalar_after_prefix

    vmovapd (%rax), %ymm5
    vmovapd 32(%rax), %ymm6
    vmovapd 64(%rax), %ymm7
    vmovapd 96(%rax), %ymm8

    vfmadd231pd %ymm5, %ymm5, %ymm1
    vfmadd231pd %ymm6, %ymm6, %ymm2
    vfmadd231pd %ymm7, %ymm7, %ymm3
    vfmadd231pd %ymm8, %ymm8, %ymm4

    addq $128, %rax
    subq $16, %rcx
    jmp .Laligned_loop

.Lscalar_after_prefix:
    // Reduce the four ymm accumulators to one
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    // Horizontal sum of ymm1 (4 doubles)
    vperm2f128 $1, %ymm1, %ymm1, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vmovsd %xmm1, %xmm0
    vaddsd %xmm0, %xmm0, %xmm0   // double the single horizontal result

    // Now handle remaining elements (rcx < 16)
    jmp .Lscalar_loop

.Lscalar_only:
    // Initially no vector accumulations
    jmp .Lscalar_loop

.Lscalar_loop:
    testq %rcx, %rcx
    jle .Ldone
    vmovsd (%rax), %xmm5
    vmulsd %xmm5, %xmm5, %xmm5
    vaddsd %xmm5, %xmm0, %xmm0
    addq $8, %rax
    decq %rcx
    jmp .Lscalar_loop

.Ldone:
    // Compute sqrt and return
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
