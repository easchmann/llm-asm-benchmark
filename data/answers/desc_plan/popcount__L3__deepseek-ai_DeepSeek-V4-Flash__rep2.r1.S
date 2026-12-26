    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %rbp
    pushq %r12

    # rdi = n, rsi = a, rdx = counts
    movq %rdi, %r8          # r8 = remaining count
    movq %rsi, %r9          # r9 = current input pointer
    movq %rdx, %r10         # r10 = current output pointer

    # Main vector loop: process 4 elements at a time while r8 >= 4
    cmpq $4, %r8
    jb  .Ltail

.Lvector_loop:
    # Load 4 unsigned longs (32 bytes) into ymm0
    vmovdqu (%r9), %ymm0

    # Extract lane 0 (bits 0-63) – use vmovq into rax
    vmovq %xmm0, %rax
    popcnt %rax, %rax
    movq %rax, (%r10)

    # Extract lane 1 – shift ymm right by 64 bits, then vmovq
    vpsrlq $64, %ymm0, %ymm1
    vmovq %xmm1, %rax
    popcnt %rax, %rax
    movq %rax, 8(%r10)

    # Extract lane 2 – shift by 128 bits
    vpsrlq $128, %ymm0, %ymm1
    vmovq %xmm1, %rax
    popcnt %rax, %rax
    movq %rax, 16(%r10)

    # Extract lane 3 – shift by 192 bits
    vpsrlq $192, %ymm0, %ymm1
    vmovq %xmm1, %rax
    popcnt %rax, %rax
    movq %rax, 24(%r10)

    # Advance pointers
    addq $32, %r9
    addq $32, %r10

    subq $4, %r8
    cmpq $4, %r8
    jae .Lvector_loop

.Ltail:
    # Handle remaining 1-3 elements
    testq %r8, %r8
    jz  .Ldone

.Ltail_loop:
    movq (%r9), %rax
    popcnt %rax, %rax
    movq %rax, (%r10)

    addq $8, %r9
    addq $8, %r10
    decq %r8
    jnz .Ltail_loop

.Ldone:
    # Restore callee-saved registers
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size popcount, .-popcount
