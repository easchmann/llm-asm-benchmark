# dot(long n, const double *x, const double *y)
# Returns double in %xmm0
# Uses SSE2 for pairwise dot product

    .text
    .globl dot
    .type dot, @function

dot:
    # Arguments:
    #   %rdi = n
    #   %rsi = x (pointer to double array)
    #   %rdx = y (pointer to double array)
    #   %xmm0 = return value

    # Save callee-saved register rbx
    pushq    %rbx

    # Initialize sum to 0.0
    xorps    %xmm0, %xmm0

    # If n <= 0, return 0.0 (but n >= 1 per spec, still handle edge case)
    testq    %rdi, %rdi
    jle      .Ldone

    # Main loop: accumulate x[i] * y[i] into %xmm0
    # We'll use a simple loop to keep things straightforward and correct.
    
    # Let's use a loop with counter in %rcx
    movq     %rdi, %rcx          # loop counter
    movq     %rsi, %rax          # pointer to x
    movq     %rdx, %rbx          # pointer to y

.Lloop:
    # Load x[i] and y[i]
    movsd    (%rax), %xmm1
    movsd    (%rbx), %xmm2
    
    # Multiply
    mulsd    %xmm2, %xmm1
    
    # Add to accumulator
    addsd    %xmm1, %xmm0
    
    # Advance pointers
    addq     $8, %rax
    addq     $8, %rbx
    
    # Decrement counter and branch
    decq     %rcx
    jne      .Lloop

.Ldone:
    # Restore callee-saved register rbx
    popq     %rbx

    ret

    .size dot, .-dot
