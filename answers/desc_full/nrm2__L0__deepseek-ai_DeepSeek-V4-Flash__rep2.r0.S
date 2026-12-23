// nrm2.S - compute sqrt(sum x[i]^2)
// Function: double nrm2(long n, const double *x)
// SysV: rdi = n, rsi = x

    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    // Use xmm0 as accumulator (sum of squares)
    xorpd %xmm0, %xmm0           // sum = 0.0

    // If n is small (< 8), use scalar loop
    cmp $8, %rdi
    jl .Lscalar

    // Vectorized: process 8 doubles per iteration with AVX2
    // Use ymm0 as accumulator for 4 lanes of 2 doubles each? Better: ymm accumulates 4 doubles.
    // We'll accumulate 4 doubles in ymm0 – normal AVX2 4-way.
    // Actually, with AVX2 we can do 4 doubles per iteration (ymm = 4 doubles)
    // But we have 2 accumulators to reduce dependency chains: use ymm0 and ymm1.
    // We'll process 8 doubles per iteration: load 2 ymm registers, fma? No, just multiply-add.

    vxorpd %ymm0, %ymm0, %ymm0  // acc0 = 0
    vxorpd %ymm1, %ymm1, %ymm1  // acc1 = 0

    // Prepare counts
    mov %rdi, %rax              // rax = n
    xor %edx, %edx              // rdx = 0 (index counter later)

    // Number of elements processed in vector loop = n - (n % 8)
    // We'll do: for i = 0; i < n-7; i += 8
    // Compute n_minus_7 = n - 7, then use that as loop bound.

    lea -7(%rdi), %rcx          // rcx = n - 7 (loop condition: i < n-7)
    test %rcx, %rcx
    jle .Lvector_done_early     // if n < 8, skip vector loop

    // Main loop: rdx = i (index) from 0 to n-8
.Lvector_loop:
    vmovupd (%rsi,%rdx,8), %ymm2     // load x[i..i+3]
    vmovupd 32(%rsi,%rdx,8), %ymm3   // load x[i+4..i+7]
    vmulpd %ymm2, %ymm2, %ymm2       // x^2
    vmulpd %ymm3, %ymm3, %ymm3
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm1, %ymm1
    add $8, %rdx
    cmp %rcx, %rdx
    jl .Lvector_loop

    // Combine accumulators: ymm0 += ymm1, then horizontal sum of 4 doubles
    vaddpd %ymm1, %ymm0, %ymm0

    // Horizontal sum of 4 doubles in ymm0: use vextractf128 and add
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0     // xmm0 = sum of 4+4? Actually now xmm0 has [low128 + high128] = both halves.
    // Now shuffle to sum remaining 2+2
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0     // low double = sum of 4

    // Now handle remainder (0..7 elements) after vector part
    // rdx is the index where vector stopped (multiple of 8)
    // Number of remaining = n - rdx
    mov %rdi, %rax
    sub %rdx, %rax                 // rax = n - i
    jz .Ldone                       // if exactly multiple of 8, jump

    // Scalar remainder loop
.Lscalar_remainder:
    movsd  (%rsi,%rdx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    dec %rax
    jnz .Lscalar_remainder
    jmp .Ldone

.Lvector_done_early:
    // If n < 8, but skip vector entirely – just go scalar from beginning
    // rdx = 0, rax = n (tail count)
    mov %rdi, %rax
    jmp .Lscalar

.Lscalar:
    // Scalar loop for all elements (when n < 8)
    // rdi = n, rsi = x
    // xmm0 currently 0 from start
    xor %edx, %edx
    mov %rdi, %rax
.Lscalar_loop:
    movsd (%rsi,%rdx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    dec %rax
    jnz .Lscalar_loop
    jmp .Ldone

.Ldone:
    // xmm0 = sum of squares, compute sqrt
    sqrtsd %xmm0, %xmm0
    // Return value in xmm0

    // Cleanup: zero upper parts? Not needed, but safe
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
