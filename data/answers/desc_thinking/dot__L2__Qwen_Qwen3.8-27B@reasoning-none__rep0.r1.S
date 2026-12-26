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
    # We'll use two accumulators to avoid latency issues
    vxorps %ymm0, %ymm0, %ymm0
    vxorps %ymm1, %ymm1, %ymm1

    # Check if n is 0
    testq %r13, %r13
    je .Ldone

    # Calculate the number of full iterations (each handles 4 elements)
    # and the remainder
    # r12 = n / 4
    # r13 = n % 4 (we'll need to be careful here)

    # Actually, let's use a cleaner approach:
    # Save n in a register, use loop counter
    # Let's restructure:

    # We already have:
    # r12 = x pointer
    # r14 = y pointer
    # r13 = n

    # We need a counter. Let's use r11 (volatile) for the main loop count
    # Actually, let's use r12 for the loop counter and save pointers differently

    # Let me redo the register allocation:
    # r12 = x pointer
    # r14 = y pointer
    # r13 = n
    # We need a loop counter, let's use r11 (which is volatile and can be used)

    # But r12 and r14 are already set. Let's use:
    # r11 as the remaining count for the main loop

    # Move n to r11
    movq %r13, %r11

    # Number of full groups of 4
    movq %r11, %rax
    shrq $2, %rax         # rax = n / 4
    movq %rax, %r10       # r10 = number of full iterations (using r10 temporarily)

    # Actually, let's just use a simple loop with decrements
    # Let me restart with cleaner logic:

    # Let me pop and restart the register allocation

    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    # Start fresh
    # rdi = n, rsi = x, rdx = y
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rsi, %r12       # r12 = x
    movq %rdx, %r14       # r14 = y
    movq %rdi, %r13       # r13 = n

    # Initialize accumulators
    vzeroall

    # If n == 0, return 0.0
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

    # Handle up to 3 remaining elements
    # Use a simple loop for the remainder
.Ltail_loop:
    # Check if we still have elements
    movq %r13, %rax
    andq $3, %rax         # This isn't right, we need a counter

    # Let me use a different approach for the tail
    # Save the remaining count
    # Actually, we can just do scalar operations for the tail

    # Let me use rax as a counter for the tail
    movq %r13, %rax
    andq $3, %rax         # rax = number of remaining elements (0-3)

    # But we need to process them one by one
    # Let's use a small loop
.Ltail_scalar:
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
    jmp .Ltail_scalar

.Lfinalize:
    # Reduce the 4 accumulator values to a single double
    # ymm0 contains [s0, s1, s2, s3]
    # Extract the low 128 bits and high 128 bits
    vmovupd %ymm0, (%rsp)      # Store ymm0 to stack
    vmovupd 16(%rsp), %xmm1    # Load high 128 bits
    vmovupd (%rsp), %xmm2      # Load low 128 bits

    # Add low and high
    vaddpd %xmm1, %xmm2, %xmm2

    # Now xmm2 has [s0+s2, s1+s3]
    # Extract the low 64 bits
    vmovsd %xmm2, (%rsp)
    vmovsd 8(%rsp), %xmm3

    # Add
    vaddsd %xmm3, %xmm2, %xmm2

    # Move result to xmm0
    vmovsd %xmm2, %xmm0

    # Clean up
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret

.Ldone:
    # n was 0, return 0.0
    vmovsd %xmm0, %xmm0       # xmm0 is already 0 from vzeroall
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size dot, .-dot
