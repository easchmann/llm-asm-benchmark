    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    // Save callee-saved register we use
    pushq %rbx

    // sum = 0
    xorl %ebx, %ebx

    // Preparation: block_count = n/4, tail_count = n%4
    movq %rdi, %r8
    movq %rdi, %r9
    shrq $2, %r8          // r8 = number of full 4-element blocks
    andq $3, %r9          // r9 = remaining elements (0..3)

    // If no full blocks, go directly to tail
    testq %r8, %r8
    jz .Ltail

    // Zero vector for blending
    vpxor %ymm0, %ymm0, %ymm0

.Lblock_loop:
    // Load 4 consecutive 64-bit values from a
    vmovdqu (%rsi), %ymm1

    // Shift right by 1 element
    vpermq $0x90, %ymm1, %ymm2
    vpblendq $0x01, %ymm0, %ymm2, %ymm2   // [0, a0, a1, a2]

    // Shift right by 2 elements
    vpermq $0x40, %ymm1, %ymm3
    vpblendq $0x03, %ymm0, %ymm3, %ymm3   // [0, 0, a0, a1]

    // Shift right by 3 elements
    vpermq $0x00, %ymm1, %ymm4
    vpblendq $0x07, %ymm0, %ymm4, %ymm4   // [0, 0, 0, a0]

    // Compute inclusive prefix within the block
    vpaddq %ymm2, %ymm1, %ymm5           // v + shift1
    vpaddq %ymm3, %ymm5, %ymm5           // + shift2
    vpaddq %ymm4, %ymm5, %ymm5           // + shift3

    // Total sum of the block = last element of prefix
    vpermq $0xFF, %ymm5, %ymm6
    vmovq %xmm6, %rax                    // rax = a0+a1+a2+a3

    // Add running sum to each element and store
    vpbroadcastq %rbx, %ymm6
    vpaddq %ymm6, %ymm5, %ymm5
    vmovdqu %ymm5, (%rdx)

    // Update running sum
    addq %rax, %rbx

    // Advance pointers
    addq $32, %rsi
    addq $32, %rdx

    // Decrement block counter
    decq %r8
    jnz .Lblock_loop

.Ltail:
    // Process remaining 0..3 elements
    testq %r9, %r9
    jz .Ldone

.Ltail_loop:
    movq (%rsi), %rax
    addq %rax, %rbx
    movq %rbx, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %r9
    jnz .Ltail_loop

.Ldone:
    popq %rbx
    ret

    .size prefix_sum, .-prefix_sum
