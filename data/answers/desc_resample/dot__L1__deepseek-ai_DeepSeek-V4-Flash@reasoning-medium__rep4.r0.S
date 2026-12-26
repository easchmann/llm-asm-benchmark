    .text
    .globl dot
    .type dot, @function
// double dot(long n, const double *x, const double *y)
// Args: rdi = n, rsi = x, rdx = y
// Returns in xmm0
dot:
    // Initialize accumulators.
    vxorpd %ymm0, %ymm0, %ymm0   // acc0 = 0.0
    vxorpd %ymm1, %ymm1, %ymm1   // acc1 = 0.0

    // Number of full 4-element vectors.
    mov %rdi, %rax
    shr $2, %rax                 // rax = n / 4
    test %rax, %rax
    jz .Lscalar                  // if no vectors, go to scalar

    // Pair count for unrolling: pair_count = vector_count / 2
    mov %rax, %r8
    shr $1, %r8                  // r8 = vector_count / 2
    test %r8, %r8
    jz .Lvec_single              // only one vector, skip pair loop

    // Main vector loop: process 2 vectors (8 doubles) per iteration.
.Lvec_pair_loop:
    vmovupd (%rsi), %ymm2        // x[i:i+3]
    vmovupd (%rdx), %ymm3        // y[i:i+3]
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0   // acc0 += x*y

    vmovupd 32(%rsi), %ymm4      // x[i+4:i+7]
    vmovupd 32(%rdx), %ymm5      // y[i+4:i+7]
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1   // acc1 += x*y

    add $64, %rsi
    add $64, %rdx
    dec %r8
    jnz .Lvec_pair_loop

    // If vector_count is odd, process one more vector.
    test $1, %rax
    jz .Lvec_combined            // even count, nothing extra
    // fall through to single vector handler

.Lvec_single:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add $32, %rsi
    add $32, %rdx

.Lvec_combined:
    // Combine the two accumulators.
    vaddpd %ymm1, %ymm0, %ymm0

    // Horizontal sum of the four lanes in ymm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0   // now xmm0 has [s0+s2, s1+s3]
    vunpckhpd %xmm0, %xmm0, %xmm1 // bring high 64 to xmm1
    vaddsd %xmm1, %xmm0, %xmm0   // final scalar in low 64 bits

.Lscalar:
    // Handle remaining elements (n % 4).
    mov %rdi, %eax
    and $3, %eax
    test %eax, %eax
    jz .Ldone

    mov %eax, %ecx               // loop count
.Lscalar_loop:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %ecx
    jnz .Lscalar_loop

.Ldone:
    vzeroupper                   // clear upper parts of YMM registers
    ret
.size dot, .-dot
    .section .note.GNU-stack,"",@progbits
