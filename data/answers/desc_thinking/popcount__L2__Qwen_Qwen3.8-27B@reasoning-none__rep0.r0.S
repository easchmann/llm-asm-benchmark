    .text
    .globl popcount
    .type popcount, @function

popcount:
    # System V calling convention:
    # %rdi = n
    # %rsi = a
    # %rdx = counts

    # Save registers we will clobber
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments
    movq %rdi, %r12   # n
    movq %rsi, %r13   # a
    movq %rdx, %r14   # counts

    # Check if n is 0 (though spec says n >= 1)
    testq %r12, %r12
    jle .Ldone

    # We'll process elements one at a time for simplicity.
    # For each element, compute the popcount.
    # Use the BMI2 POPCNT instruction if available, but since we can't guarantee it,
    # we'll use a software approach or check for POPCNT support.
    # Actually, let's use a portable approach using bit manipulation.
    #
    # Alternative: use the POPCNT instruction which is in SSE4.2 / BMI.
    # The problem statement says we may use SSE2, AVX, AVX2. POPCNT is not AVX2,
    # it's a separate instruction. Let me think about this.
    #
    # Actually, POPCNT is a general-purpose instruction, not strictly SSE/AVX.
    # Let me use a standard software popcount algorithm.
    #
    # Classic 64-bit popcount:
    # x = x - ((x >> 1) & 0x5555555555555555)
    # x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    # x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    # x = x * 0x0101010101010101
    # result = (x >> 56) & 0x7F

    # Let's use this approach.
    # Loop over n elements

.Lloop:
    # Load a[i]
    movq (%r13), %rax

    # Compute popcount of %rax
    # Step 1
    movq %rax, %rcx
    shrq $1, %rcx
    andq $0x5555555555555555, %rcx
    subq %rcx, %rax

    # Step 2
    movq %rax, %rcx
    andq $0x3333333333333333, %rcx
    movq %rax, %rdx
    shrq $2, %rdx
    andq $0x3333333333333333, %rdx
    addq %rcx, %rdx
    movq %rdx, %rax

    # Step 3
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq $0x0F0F0F0F0F0F0F0F, %rax

    # Step 4
    movq %rax, %rcx
    mulq $0x0101010101010101, %rcx
    # The product is in %rdx:%rcx. We want the upper 8 bits of %rcx (bits 56-63).
    shrq $56, %rcx
    movq %rcx, %rax

    # Store result to counts[i]
    movq %rax, (%r14)

    # Advance pointers
    addq $8, %r13
    addq $8, %r14

    # Decrement n
    decq %r12
    jne .Lloop

.Ldone:
    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size popcount, .-popcount
