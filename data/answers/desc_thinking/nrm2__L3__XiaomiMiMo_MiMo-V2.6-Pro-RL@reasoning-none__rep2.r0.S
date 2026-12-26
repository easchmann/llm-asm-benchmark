    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    // Arguments:
    // %rdi: n (long)
    // %rsi: x (const double *)
    
    // Check if n is small. If so, use a simple but effective loop.
    // This avoids setup overhead for small arrays. The threshold is arbitrary.
    cmpq    $40, %rdi
    jl      .Lsimple_loop

    // ====================================================================
    // Vectorized loop processing 64 doubles (4 AVX vectors) at a time.
    // This loop is manually unrolled to hide the high latency of the
    // floating-point addition and multiplication instructions.
    // ====================================================================

.Lvector_setup:
    vxorpd  %ymm0, %ymm0, %ymm0       // ymm0 = acc1_0, acc1_1, acc1_2, acc1_3 (initialized to 0.0)
    vxorpd  %ymm1, %ymm1, %ymm1       // ymm1 = acc2_0, acc2_1, acc2_2, acc2_3 (initialized to 0.0)
    vxorpd  %ymm2, %ymm2, %ymm2       // ymm2 = acc3_0, acc3_1, acc3_2, acc3_3 (initialized to 0.0)
    vxorpd  %ymm3, %ymm3, %ymm3       // ymm3 = acc4_0, acc4_1, acc4_2, acc4_3 (initialized to 0.0)
    
    movq    %rdi, %rcx                // Move n to %rcx as a loop counter
    
    // Main loop: process 64 doubles per iteration.
    // Each iteration processes 8 vectors of 8 doubles each.
.Lvector_loop:
    vmovapd (%rsi), %ymm4           // Load 8 doubles from x
    vmulpd  %ymm4, %ymm4, %ymm4       // Square them: ymm4 *= ymm4
    vaddpd  %ymm4, %ymm0, %ymm0       // Add to accumulator 1

    vmovapd 32(%rsi), %ymm5         // Load the next 8 doubles
    vmulpd  %ymm5, %ymm5, %ymm5       // Square them
    vaddpd  %ymm5, %ymm1, %ymm1       // Add to accumulator 2

    vmovapd 64(%rsi), %ymm6         // ...
    vmulpd  %ymm6, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovapd 96(%rsi), %ymm7         // ...
    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    // Second half of the unrolled iteration
    vmovapd 128(%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovapd 160(%rsi), %ymm5
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovapd 192(%rsi), %ymm6
    vmulpd  %ymm6, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovapd 224(%rsi), %ymm7
    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $32, %rsi               // Advance pointer by 64 doubles (512 bytes)
    subq    $64, %rcx               // Decrement counter by number of processed elements
    cmpq    $64, %rcx               // Compare counter with loop chunk size
    jge     .Lvector_loop           // If enough elements remain, loop again

.Lvector_cleanup:
    // At this point, 0 to 63 elements may remain.
    // Add the four partial sums from the main loop into %ymm0.
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    // Now, vectorize the remaining elements.
    // The loop condition is `cmpq $8, %rcx; jge`
    cmpq    $8, %rcx
    jl      .Lvector_final_sum

.Lvector_tail_loop:
    vmovapd (%rsi), %ymm4           // Load 8 doubles
    vmulpd  %ymm4, %ymm4, %ymm4       // Square them
    vaddpd  %ymm4, %ymm0, %ymm0       // Add to the single accumulator
    
    addq    $32, %rsi               // Advance pointer
    subq    $8, %rcx                // Decrement counter
    cmpq    $8, %rcx                // Check if we have at least 8 elements left
    jge     .Lvector_tail_loop

.Lvector_final_sum:
    // Horizontally sum the 4 doubles in the vector accumulator %ymm0.
    // %ymm0 = [a, b, c, d] (these are already partial sums)
    vextractf128 $1, %ymm0, %xmm1    // xmm1 = [c, d, 0, 0]
    vaddpd  %xmm1, %xmm0, %xmm0       // xmm0 = [a+c, b+d, 0, 0]
    vpermilpd $1, %xmm0, %xmm1       // xmm1 = [b+d, a+c, 0, 0]
    vaddsd  %xmm1, %xmm0, %xmm0       // xmm0 = [(a+c)+(b+d), ...]
  
    // xmm0 now holds the sum of squares from the vectorized part.

    // Check if any scalar elements are left (0 to 7 remaining in %rcx).
    // We can jump to the final scalar summation part of the simple loop.
    testq   %rcx, %rcx
    jz      .Lsq_final
    jmp     .Lsimple_scalar_loop

    // ====================================================================
    // Simple loop for small n or for handling the tail (0-7 elements).
    // %rcx must hold the remaining count. %rsi must hold the pointer.
    // %xmm0 will hold the sum.
    // ====================================================================
.Lsimple_loop:
    xorpd   %xmm0, %xmm0             // Clear sum accumulator
.Lsimple_scalar_loop:
    movsd   (%rsi), %xmm1         // Load one double
    
    // This branch checks if there are at least 2 elements left to use `vfmadd`.
    // This avoids using FMA for a single element which can be slower.
    cmpq    $2, %rcx
    jl      .Lsimple_last_one

    // If >= 2 elements left, process the current one and the next one using FMA.
    // This is slightly more efficient than `mulsd`/`addsd`.
    vfmadd231sd (%rsi), %xmm1, %xmm0 // xmm0 += *rsi * xmm1
    
    addq    $8, %rsi
    movsd   (%rsi), %xmm1
    vfmadd231sd (%rsi), %xmm1, %xmm0
    
    addq    $8, %rsi
    subq    $2, %rcx
    cmpq    $1, %rcx                  // Check if exactly one is left
    jne     .Lsimple_scalar_loop
.Lsimple_last_one:
    // Exactly one left.
    vfmadd231sd (%rsi), %xmm1, %xmm0 // Uses xmm1 which was loaded for this iteration.

.Lsq_final:
    // xmm0 now contains the sum of squares, clad in SSE ("scalar in vector") form.
    sqrtsd  xmm0, xmm0
    ret

    .size nrm2, .-nrm2

