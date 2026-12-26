/*
 * void trmv(long n, const double *L, const double *x, double *y)
 * 
 * y = L * x, where L is n x n lower triangular (row-major, j <= i).
 * 
 * System V x86-64 calling convention:
 *   %rdi = n
 *   %rsi = L
 *   %rdx = x
 *   %rcx = y
 *
 * We iterate over rows i = 0..n-1.
 * For each row i, y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
 */

    .text
    .globl trmv
    .type trmv, @function

trmv:
    # %rdi = n
    # %rsi = L
    # %rdx = x
    # %rcx = y

    # Save callee-saved registers we'll use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save the arguments in callee-saved registers for clarity
    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # L
    movq    %rdx, %r14      # x
    movq    %rcx, %r15      # y

    testq   %r12, %r12
    je      .Ldone

    # We'll loop over i from 0 to n-1
    # %r8 = i (row index)
    # For each row, we compute dot product of row i of L (elements 0..i) with x (elements 0..i)

    # To optimize, we can unroll the inner loop by 8 (using AVX) or just do scalar.
    # Let's do a simple scalar approach first, then consider vectorization.
    
    # Actually, let's use AVX256 for the inner dot product to speed things up.
    # For each row i, we need to compute sum_{j=0}^{i} L[i*n+j] * x[j]
    
    # The inner loop length is i+1, which varies.
    
    # Approach: For each row i, we'll do a dot product of (i+1) elements.
    # We can vectorize the dot product using AVX.
    
    # Let's use a straightforward scalar implementation for correctness,
    # and consider vectorization.

    # Simple scalar approach:
    # for i = 0 to n-1:
    #   y[i] = 0
    #   for j = 0 to i:
    #     y[i] += L[i*n + j] * x[j]

    xorq    %r8, %r8        # i = 0

.Louter_loop:
    # Start of row i
    # Compute L row pointer: L + i*n
    # %r9 = i*n
    movq    %r12, %r9
    imulq   %r8, %r9
    addq    %r13, %r9       # %r9 = &L[i*n] = pointer to start of row i

    # Now compute dot product of x[0..i] with L row [0..i]
    # Result stored in y[i]

    # We'll use SSE/AVX for the dot product.
    # Let's use YMM registers (256-bit) to process 4 doubles at a time.

    # Initialize accumulators
    xorps   %xmm0, %xmm0    # accumulator (lower 128 bits)
    xorps   %xmm1, %xmm1    # not needed, just use scalar or two xmm

    # Actually, let's use a simpler approach with AVX:
    # Process 4 elements at a time from the start.

    # Let's count how many elements: i+1
    movq    %r8, %rcx
    incq    %rcx            # rcx = i + 1 = number of elements

    # Pointers:
    # %r9 = L row start
    # %r14 = x start
    # We'll advance both.

    # Number of full groups of 4:
    movq    %rcx, %r10
    shrq    %r10, 2         # r10 = (i+1) / 4
    andq    $3, %rcx        # rcx = (i+1) % 4  (remaining elements)

    # AVX registers for accumulation: 4 doubles total
    # We'll use ymm0..ymm3? No, better to use 2 ymm registers for partial sums,
    # or just do it with 4 xmm registers and combine.
    
    # Simpler: use 4 scalar xmm accumulators, or 1 ymm accumulator.
    # Let's use 4 scalar double accumulators in xmm registers.
    
    xorps   %xmm0, %xmm0    # acc for lane 0
    xorps   %xmm1, %xmm1    # acc for lane 1
    xorps   %xmm2, %xmm2    # acc for lane 2
    xorps   %xmm3, %xmm3    # acc for lane 3

    # Vector loop for full groups of 4
    jne     .Lskip_vec      # if no full groups, skip
    # Actually, jne checks ZF which is set by the andq. If rcx (remainder) is 0, 
    # we still might have full groups. Let me restructure.

    # Let me redo:
    # Number of elements = i+1
    # Full groups of 4: (i+1) >> 2
    # Remainder: (i+1) & 3

    # I already have r10 = full groups, rcx = remainder
    # But jne %rcx would skip if remainder is non-zero. That's wrong.
    # I need to check r10 for the vector loop.

    # Let me restart the inner computation more carefully.

    # Move to a label and redo
    jmp     .Linner_setup

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    # --- Inner loop setup (reached via jump) ---
.Linner_setup:
    # %r8 = i, %r9 = &L[i*n], %r12 = n, %r14 = x, %r15 = y
    # Compute number of elements: i + 1
    movq    %r8, %rcx
    incq    %rcx            # rcx = i + 1

    # Split into full 4-element groups and remainder
    movq    %rcx, %r10
    shrq    %r10, 2         # r10 = (i+1) / 4  (full AVX groups)
    andq    $3, %rcx        # rcx = (i+1) % 4   (remainder)

    # Initialize 4 scalar accumulators
    xorps   %xmm0, %xmm0    # acc0
    xorps   %xmm1, %xmm1    # acc1
    xorps   %xmm2, %xmm2    # acc2
    xorps   %xmm3, %xmm3    # acc3

    # Vectorized loop for full groups
    # Each iteration processes 4 elements:
    #   L[row + 4*k + 0..3] * x[4*k + 0..3]
    
    testq   %r10, %r10
    je      .Lscalar_remainder

.Lvec_loop:
    # Load 4 doubles from L row: [%r9], [%r9+8], [%r9+16], [%r9+24]
    # Load 4 doubles from x: [%r14], [%r14+8], [%r14+16], [%r14+24]
    movsd   0(%r9), %xmm4
    movsd   8(%r9), %xmm5
    movsd   16(%r9), %xmm6
    movsd   24(%r9), %xmm7

    movsd   0(%r14), %xmm8
    movsd   8(%r14), %xmm9
    movsd   16(%r14), %xmm10
    movsd   24(%r14), %xmm11

    # Multiply and add
    mulsd   %xmm8, %xmm4
    mulsd   %xmm9, %xmm5
    mulsd   %xmm10, %xmm6
    mulsd   %xmm11, %xmm7

    addsd   %xmm4, %xmm0
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm2
    addsd   %xmm7, %xmm3

    # Advance pointers
    addq    $32, %r9        # next 4 doubles in L row
    addq    $32, %r14       # next 4 doubles in x
    decq    %r10
    jne     .Lvec_loop

.Lscalar_remainder:
    # Process remaining elements (0 to 3)
    testq   %rcx, %rcx
    je      .Lstore_result

    # rcx = 1, 2, or 3 remaining elements
    # These are at positions [processed .. i]
    
.Lrem1:
    # First remaining element
    movsd   0(%r9), %xmm4
    movsd   0(%r14), %xmm8
    mulsd   %xmm8, %xmm4
    addsd   %xmm4, %xmm0
    addq    $8, %r9
    addq    $8, %r14
    decq    %rcx
    je      .Lstore_result

.Lrem2:
    # Second remaining element
    movsd   0(%r9), %xmm5
    movsd   0(%r14), %xmm9
    mulsd   %xmm9, %xmm5
    addsd   %xmm5, %xmm1
    addq    $8, %r9
    addq    $8, %r14
    decq    %rcx
    je      .Lstore_result

.Lrem3:
    # Third remaining element
    movsd   0(%r9), %xmm6
    movsd   0(%r14), %xmm10
    mulsd   %xmm10, %xmm6
    addsd   %xmm6, %xmm2
    addq    $8, %r9
    addq    $8, %r14
    decq    %rcx
    je      .Lstore_result

    # Fourth element would have been handled in vector loop, but if rcx was 4
    # that's impossible since we already divided. Actually rcx max is 3.

    # Wait, if rcx = 3, we process 3 more. But the 4th lane accumulator xmm3
    # might not have been used if i+1 < 4 in that lane. That's fine, it stays 0.

.Lstore_result:
    # Combine the 4 accumulators: result = xmm0 + xmm1 + xmm2 + xmm3
    # But note: for lanes that weren't fully processed, the extra accumulators
    # are zero (since we initialized to 0 and only added to used lanes).
    # However, this approach has a bug: the vector loop adds to xmm0..xmm3
    # for EACH group of 4. But the lanes are interleaved. Let me reconsider.
    
    # Actually, my approach is wrong. In the vector loop, for each group of 4,
    # I'm adding the j=0 element to xmm0, j=1 to xmm1, etc. But the next group
    # of 4 should add to the SAME accumulators. That's correct for a dot product!
    # Because dot product is sum of all products, and we're summing each lane
    # separately then combining at the end. This is correct.
    
    # But wait: the mapping is:
    # Group k, element 0 -> xmm0
    # Group k, element 1 -> xmm1  
    # Group k, element 2 -> xmm2
    # Group k, element 3 -> xmm3
    # This is correct! Each product is added to exactly one accumulator,
    # and at the end we sum all 4 accumulators.

    # Sum: xmm0 + xmm1 + xmm2 + xmm3
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0

    # Store result to y[i]
    # y + i*8
    movq    %r8, %rax
    imulq   $8, %rax
    addq    %r15, %rax
    movsd   %xmm0, 0(%rax)

    # Next row
    incq    %r8
    cmpq    %r12, %r8
    jl      .Louter_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
