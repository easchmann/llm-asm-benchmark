    .text
    .globl popcount
    .type popcount, @function
popcount:
    # System V AMD64 ABI:
    # %rdi = n
    # %rsi = a
    # %rdx = counts

    # Save callee-saved registers we use: r12, r13
    pushq %rbp
    pushq %r12
    pushq %r13
    movq %rsp, %rbp

    # Set up base pointers
    movq %rsi, %r12   # r12 = a
    movq %rdx, %r13   # r13 = counts

    # Compute full_blocks = n >> 3, remainder = n & 7
    movq %rdi, %rax
    shrq $3, %rax     # rax = n / 8 (full_blocks)
    andq %rdi, %rdi
    # Wait, we need remainder. Let's recompute.
    movq %rdi, %rcx
    andq $7, %rcx     # rcx = n % 8 (remainder)

    # Main vectorized loop: process 8 elements at a time
    # Loop counter in %rax (full_blocks)
    .Lvector_loop:
    cmpq $0, %rax
    je  .Lvector_done
    vmovdqu %ymm0, (%r12)
    vpopcntq %ymm0, %ymm1
    vmovdqu %ymm1, (%r13)
    addq $64, %r12
    addq $64, %r13
    decq %rax
    jmp .Lvector_loop

.Lvector_done:
    # Scalar remainder loop
    cmpq $0, %rcx
    je  .Ldone

.Lscalar_loop:
    cmpq $0, %rcx
    je  .Ldone
    movq (%r12), %rax
    popcntq %rax, %rax
    movq %rax, (%r13)
    addq $8, %r12
    addq $8, %r13
    decq %rcx
    jmp .Lscalar_loop

.Ldone:
    # Epilogue
    popq %r13
    popq %r12
    popq %rbp
    ret
    .size popcount, .-popcount
