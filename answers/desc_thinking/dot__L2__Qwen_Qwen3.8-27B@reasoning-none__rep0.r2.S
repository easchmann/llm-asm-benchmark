# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# Function: double dot(long n, const double *x, const double *y)
# Compute dot product: sum over i of x[i] * y[i]

.text
.globl dot
.type dot, @function

dot:
    # System V calling convention for x86-64:
    # rdi = n (long, 64-bit integer)
    # rsi = x (pointer to first vector)
    # rdx = y (pointer to second vector)
    # Return value in xmm0 (double)

    # Use AVX2 for efficient vectorized dot product
    # We'll process 4 doubles at a time using ymm registers

    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # %rdi = n, %rsi = x, %rdx = y
    movq %rdi, %r13       # r13 = n
    movq %rsi, %r12       # r12 = x pointer
    movq %rdx, %r14       # r14 = y pointer

    # Initialize sum accumulator to 0.0
    # We'll use one accumulator with 4 lanes
    vzeroall

    # Check if n is 0
    testq %r13, %r13
    je .Ldone

    # Main loop: process 4 doubles at a time
    # r12 = x ptr, r14 = y ptr, r13 = remaining count
    # Use r10 as loop counter for the unrolled part

    # Compute number of iterations for 4-element groups
    movq %r13, %r10
    shrq $2, %r10         # r10 = n / 4

    # Main loop
.Lloop:
    testq %r10, %r10
    je .Ltail

    # Load 4 doubles from x
    vmovupd (%r12), %ymm2
    # Load 4 doubles from y
    vmovupd (%r14), %ymm3

    # Multiply and add to accumulator
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    # Advance pointers by 32 bytes (4 * 8)
    addq $32, %r12
    addq $32, %r14

    # Decrement loop counter
    decq %r10
    jmp .Lloop

.Ltail:
    # Handle remaining elements (0 to 3)
    # n % 4
    movq %r13, %rax
    andq $3, %rax         # rax = n % 4
    testq %rax, %rax
    je .Lfinalize

    # Handle up to 3 remaining elements using scalar operations
.Ltail_loop:
    testq %rax, %rax
    je .Lfinalize

    # Load scalar x and y
    vmovsd (%r12), %xmm2
    vmovsd (%r14), %xmm3
    vmulpd %xmm3, %xmm2, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0

    addq $8, %r12
    addq $8, %r14
    decq %rax
    jmp .Ltail_loop

.Lfinalize:
    # Reduce the 4 accumulator values to a single double
    # ymm0 contains [s0, s1, s2, s3]
    # We need to sum all 4 lanes: s0 + s1 + s2 + s3

    # Extract high 128 bits and add to low 128 bits
    vmovupd %ymm0, 0(%rsp)       # Store ymm0 to stack (32 bytes)
    vmovupd 16(%rsp), %ymm1      # Load high 128 bits into ymm1
    vmovupd 0(%rsp), %ymm2       # Load low 128 bits into ymm2

    # Add low and high 128-bit halves
    vaddpd %ymm1, %ymm2, %ymm2

    # Now ymm2 has [s0+s2, s1+s3, s1+s3, s1+s3]
    # We need to extract the two 64-bit values and add them
    # Move the lower 128 bits to get [s0+s2, s1+s3]
    vmovupd %ymm2, 0(%rsp)       # Store again

    # Load the two double values
    vmovsd 0(%rsp), %xmm3        # s0+s2
    vmovsd 8(%rsp), %xmm4        # s1+s3

    # Add them
    vaddsd %xmm4, %xmm3, %xmm3

    # Move result to xmm0 (the return register)
    vmovsd %xmm3, %xmm0

    # Clean up
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret

.Ldone:
    # n was 0, return 0.0 (xmm0 is already 0 from vzeroall)
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size dot, .-dot
