# x86-64 Linux, System V ABI
# GNU assembler, AT&T syntax

.text
.globl dot
.type dot, @function

dot:
    # rdi = n
    # rsi = x
    # rdx = y
    # Return value in xmm0

    # n is at least 1

    # Use SSE2 with 4-wide unrolled loop for better performance
    # We'll process 4 elements at a time

    # Save registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Load n
    movq    %rdi, %r12  # n

    # Set up pointers
    movq    %rsi, %rbx  # x pointer
    movq    %rdx, %r13  # y pointer

    # Zero out accumulators
    xorps   %xmm0, %xmm0
    xorps   %xmm1, %xmm1
    xorps   %xmm2, %xmm2
    xorps   %xmm3, %xmm3

    # Set up remaining count
    movq    %r12, %r14  # remaining

    # Main loop: process 4 elements at a time
    # We need r14 >= 4 to enter this loop
    cmpl    $4, %r14
    jb      .Ltail

.Lloop4:
    # Load 4 doubles from x
    movsd   0(%rbx), %xmm4
    movsd   8(%rbx), %xmm5
    movsd   16(%rbx), %xmm6
    movsd   24(%rbx), %xmm7

    # Load 4 doubles from y
    movsd   0(%r13), %xmm8
    movsd   8(%r13), %xmm9
    movsd   16(%r13), %xmm10
    movsd   24(%r13), %xmm11

    # Multiply and add
    mulsd   %xmm8, %xmm4
    addsd   %xmm4, %xmm0

    mulsd   %xmm9, %xmm5
    addsd   %xmm5, %xmm1

    mulsd   %xmm10, %xmm6
    addsd   %xmm6, %xmm2

    mulsd   %xmm11, %xmm7
    addsd   %xmm7, %xmm3

    # Advance pointers
    addq    $32, %rbx
    addq    $32, %r13
    subq    $4, %r14

    # Check if we can continue
    cmpl    $4, %r14
    jae     .Lloop4

.Ltail:
    # Handle remaining elements (0-3)
    # r14 is the remaining count

    # If 3 remaining
    cmpl    $3, %r14
    jb      .Ltail2

    movsd   0(%rbx), %xmm4
    movsd   0(%r13), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm0
    addq    $8, %rbx
    addq    $8, %r13
    decq    %r14

.Ltail2:
    # If 2 remaining
    cmpl    $2, %r14
    jb      .Ltail3

    movsd   0(%rbx), %xmm4
    movsd   0(%r13), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm1
    addq    $8, %rbx
    addq    $8, %r13
    decq    %r14

.Ltail3:
    # If 1 remaining
    cmpl    $1, %r14
    jb      .Lsum

    movsd   0(%rbx), %xmm4
    movsd   0(%r13), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2

.Lsum:
    # Sum all four accumulators
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0

    # Pop registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

.size dot, .-dot

.section .note.GNU-stack,"",@progbits
