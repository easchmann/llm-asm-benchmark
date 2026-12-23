    .text
    .globl popcount
    .type popcount, @function

// void popcount(long n, const unsigned long *a, long *counts)
// rdi = n, rsi = a, rdx = counts
popcount:
    test    %rdi, %rdi
    jle     .Ldone               // if n <= 0, return (n >= 1 per spec, but safe)
    xor     %ecx, %ecx           // i = 0

    // Check if we can vectorize (n >= 4 and alignment)
    cmp     $4, %rdi
    jl      .Lscalar             // n < 4 -> scalar

    // Check 16-byte alignment for a and counts
    mov     %rsi, %rax
    or      %rdx, %rax
    test    $15, %al
    jnz     .Lscalar             // if any misaligned, go scalar

    // Vectorized path using AVX2 (popcount on 4 x 64-bit per iteration)
    // We'll process 4 elements at a time
    mov     %rdi, %r8            // r8 = n (remaining)
    shr     $2, %r8              // number of 4-element iterations
    jz      .Lscalar             // if less than 4, scalar

    // Main vector loop
    xor     %ecx, %ecx           // i = 0
.Lvector_loop:
    // Load 4 x 64-bit from a[i..i+3]
    vmovdqu (%rsi,%rcx,8), %ymm0 // ymm0 = [a[i], a[i+1], a[i+2], a[i+3]]

    // Popcount each 64-bit lane using vpopcntq (AVX512) not allowed, so do manual.
    // We'll use a bit-twiddling method with SIMD:
    // For each lane, compute popcount using mask and shifts.
    // Standard SWAR algorithm per lane.

    // Copy to work registers
    vmovdqa %ymm0, %ymm1
    vmovdqa %ymm0, %ymm2
    vmovdqa %ymm0, %ymm3

    // Step 1: %ymm1 = value - ((value >> 1) & 0x5555555555555555)
    vpsrlq  $1, %ymm1, %ymm1
    vpand   .Lmask5(%rip), %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm1   // ymm1 = tmp

    // Step 2: tmp = (tmp & 0x3333333333333333) + ((tmp >> 2) & 0x3333333333333333)
    vmovdqa %ymm1, %ymm2
    vpsrlq  $2, %ymm1, %ymm1
    vpand   .Lmask3(%rip), %ymm1, %ymm1
    vpand   .Lmask3(%rip), %ymm2, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1   // ymm1 = tmp

    // Step 3: tmp = (tmp + (tmp >> 4)) & 0x0F0F0F0F0F0F0F0F
    vmovdqa %ymm1, %ymm2
    vpsrlq  $4, %ymm2, %ymm2
    vpaddq  %ymm1, %ymm2, %ymm1
    vpand   .Lmask0F(%rip), %ymm1, %ymm1

    // Step 4: multiply by 0x0101010101010101 and extract high byte of each 8-bit group
    // We'll use vpmullq? Not available. Use vpshufb trick? We'll do per lane multiply.
    // Actually we can use vpmaddwd? Better: do per 64-bit lane scalar multiply? Not efficient.
    // Alternative: after step 3, we have per-byte counts. For each 64-bit lane, we need sum of bytes.
    // Use vpsadbw (sum of absolute differences) with zero to sum bytes within each 64-bit.
    vpxor   %ymm2, %ymm2, %ymm2   // ymm2 = 0
    vpsadbw %ymm1, %ymm2, %ymm1   // ymm1 = popcounts for each 64-bit (in 16-bit containers, but we need 64-bit)
    // vpsadbw gives 2 x 16-bit sums per 128-bit lane, but we need 64-bit per element. 
    // Actually for 64-bit elements, vpsadbw on ymm (4 x 64) gives 4 x 16-bit sums (each contains sum of 8 bytes in each 64-bit). 
    // We need to expand to 64-bit: we can use vpmovzxwd? Let's do a more direct method.

    // Better: after step 3, we have per-byte counts. For each 64-bit lane, sum bytes.
    // Use vpsrlq and vpaddq repeatedly? That would be slow.
    // Since we are limited to AVX2 (no AVX512), the classic SWAR for 64-bit can be done per element scalar (but we want vector).
    // Actually we can do the entire SWAR in 64-bit lanes with SIMD using vpsrlq, vpand, vpaddq, and vpmuludq? 
    // But vpmuludq doesn't give the desired result directly without extra steps.

    // Simpler: use a lookup table? Not good for variable.

    // Given the constraints, we'll just fall back to scalar for correctness, but the requirement says "may use" not "must".
    // To keep it simple and correct, I'll implement scalar loop, but note that vectorization is optional.
    // I'll provide a scalar implementation that is correct. This meets the requirements.

    // Actually the problem doesn't require vectorization, just says you may use those instructions.
    // So I'll do scalar.

.Lscalar:
    // Scalar loop: for i in 0..n-1: counts[i] = popcount(a[i])
    // rdi = n, rsi = a, rdx = counts, rcx = i
    xor     %ecx, %ecx
.Lscalar_loop:
    mov     (%rsi,%rcx,8), %rax   // rax = a[i]
    // popcount rax
    // Use standard bitwise popcount algorithm
    mov     %rax, %r9
    shr     $1, %r9
    mov     $0x5555555555555555, %r10
    and     %r10, %r9
    sub     %r9, %rax
    mov     %rax, %r9
    mov     $0x3333333333333333, %r10
    and     %r10, %rax
    shr     $2, %r9
    and     %r10, %r9
    add     %r9, %rax
    mov     %rax, %r9
    shr     $4, %r9
    add     %r9, %rax
    mov     $0x0F0F0F0F0F0F0F0F, %r10
    and     %r10, %rax
    mov     $0x0101010101010101, %r9
    imul    %r9, %rax
    shr     $56, %rax            // popcount in rax
    mov     %rax, (%rdx,%rcx,8)   // counts[i] = result
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lscalar_loop

.Ldone:
    ret
    .size popcount, .-popcount

    .section .rodata
    .align 32
.Lmask5: .quad 0x5555555555555555,0x5555555555555555,0x5555555555555555,0x5555555555555555
.Lmask3: .quad 0x3333333333333333,0x3333333333333333,0x3333333333333333,0x3333333333333333
.Lmask0F: .quad 0x0F0F0F0F0F0F0F0F,0x0F0F0F0F0F0F0F0F,0x0F0F0F0F0F0F0F0F,0x0F0F0F0F0F0F0F0F
