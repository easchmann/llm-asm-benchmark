    .text
    .globl trmv
    .type trmv, @function

trmv:
    # void trmv(long n, const double *L, const double *x, double *y)
    # %rdi = n
    # %rsi = L
    # %rdx = x
    # %rcx = y

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # L
    movq    %rdx, %r14      # x
    movq    %rcx, %r15      # y

    testq   %r12, %r12
    je      .Ldone

    xorq    %r8, %r8        # i = 0

.Louter_loop:
    # %r8 = i (row index)
    # Compute pointer to row i of L: L + i*n
    movq    %r12, %r9
    imulq   %r8, %r9
    addq    %r13, %r9       # %r9 = &L[i*n]

    # Number of elements in this row's dot product: i + 1
    movq    %r8, %r10
    incq    %r10            # %r10 = i + 1

    # Pointer to x + i (we only need first i+1 elements, starting at x[0])
    # Wait, x is the full vector, and for row i we need x[0..i]
    # So we start at x[0] each time? No, x is the same vector.
    # For row i: y[i] = sum_{j=0}^{i} L[i][j] * x[j]
    # So we need x[0], x[1], ..., x[i]
    # The L row starts at L + i*n, and we take first i+1 elements.
    # The x elements are x[0] through x[i], so x pointer starts at %r14 + 0
    
    # Let me re-examine: L is row-major, so row i is at L + i*n.
    # Element L[i][j] is at L + i*n + j.
    # For the dot product for y[i], we need j from 0 to i.
    # So we need L[i][0], L[i][1], ..., L[i][i] and x[0], x[1], ..., x[i].
    
    # So the L pointer should be at &L[i*n + 0] = L + i*n
    # And the x pointer should be at &x[0] = x
    # We iterate j from 0 to i.
    
    # Reset x pointer to start
    movq    %r14, %r11      # %r11 = &x[0]
    # %r9 = &L[i*n + 0] = &L[i*n]
    
    # Split into full 4-element groups and remainder
    movq    %r10, %rcx
    shrq    $2, %rcx        # %rcx = (i+1) / 4 (full groups)
    andq    $3, %r10        # %r10 = (i+1) % 4 (remainder)

    # Initialize 4 scalar accumulators
    xorps   %xmm0, %xmm0    # acc0
    xorps   %xmm1, %xmm1    # acc1
    xorps   %xmm2, %xmm2    # acc2
    xorps   %xmm3, %xmm3    # acc3

    # Vectorized loop for full groups of 4
    # %r9 = pointer to current position in L row
    # %r11 = pointer to current position in x
    testq   %rcx, %rcx
    je      .Lscalar_remainder

.Lvec_loop:
    # Load 4 doubles from L row
    movsd   0(%r9), %xmm4
    movsd   8(%r9), %xmm5
    movsd   16(%r9), %xmm6
    movsd   24(%r9), %xmm7

    # Load 4 doubles from x
    movsd   0(%r11), %xmm8
    movsd   8(%r11), %xmm9
    movsd   16(%r11), %xmm10
    movsd   24(%r11), %xmm11

    # Multiply and accumulate
    mulsd   %xmm8, %xmm4
    mulsd   %xmm9, %xmm5
    mulsd   %xmm10, %xmm6
    mulsd   %xmm11, %xmm7

    addsd   %xmm4, %xmm0
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm2
    addsd   %xmm7, %xmm3

    # Advance pointers
    addq    $32, %r9
    addq    $32, %r11
    decq    %rcx
    jne     .Lvec_loop

.Lscalar_remainder:
    # Process remaining elements (0 to 3)
    testq   %r10, %r10
    je      .Lstore_result

.Lrem1:
    movsd   0(%r9), %xmm4
    movsd   0(%r11), %xmm8
    mulsd   %xmm8, %xmm4
    addsd   %xmm4, %xmm0
    addq    $8, %r9
    addq    $8, %r11
    decq    %r10
    je      .Lstore_result

.Lrem2:
    movsd   0(%r9), %xmm5
    movsd   0(%r11), %xmm9
    mulsd   %xmm9, %xmm5
    addsd   %xmm5, %xmm1
    addq    $8, %r9
    addq    $8, %r11
    decq    %r10
    je      .Lstore_result

.Lrem3:
    movsd   0(%r9), %xmm6
    movsd   0(%r11), %xmm10
    mulsd   %xmm10, %xmm6
    addsd   %xmm6, %xmm2
    addq    $8, %r9
    addq    $8, %r11
    decq    %r10
    je      .Lstore_result

.Lstore_result:
    # Combine the 4 accumulators
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0

    # Store result to y[i]
    movq    %r8, %rax
    imulq   $8, %rax
    addq    %r15, %rax
    movsd   %xmm0, 0(%rax)

    # Next row
    incq    %r8
    cmpq    %r12, %r8
    jl      .Louter_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
