    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    #   %rdi = n
    #   %rsi = a
    #   %rdx = counts

    # Save original n in %rbx
    movq    %rdi, %rbx

    # Compute n/4 and n%4
    movq    %rdi, %rax
    shrq    $2, %rax            # %rax = n / 4
    movq    %rax, %r14          # %r14 = n4 (number of full vector iterations)

    movq    %rdi, %r15
    andq    $3, %r15            # %r15 = remainder (0..3)

    # Set pointers for main loop
    movq    %rsi, %r12          # %r12 = a pointer
    movq    %rdx, %r13          # %r13 = counts pointer

    # Main vector loop: process 4 elements per iteration
    xorq    %rcx, %rcx          # loop counter

.Lmain_loop:
    cmpq    %r14, %rcx
    jge     .Lremainder

    # Load 4 unsigned longs from a into ymm0
    vmovdqu (%r12), %ymm0

    # Popcount each of the 4 lanes using scalar POPCNT
    # Lane 0
    vextracti128 $0, %ymm0, %xmm1
    vmovq   %xmm1, %rax
    popcnt  %rax, %rax
    movq    %rax, (%r13)

    # Lane 1
    vpextrq $1, %xmm1, %rax
    popcnt  %rax, %rax
    movq    %rax, 8(%r13)

    # Lane 2
    vextracti128 $1, %ymm0, %xmm1
    vmovq   %xmm1, %rax
    popcnt  %rax, %rax
    movq    %rax, 16(%r13)

    # Lane 3
    vpextrq $1, %xmm1, %rax
    popcnt  %rax, %rax
    movq    %rax, 24(%r13)

    # Advance pointers by 32 bytes (4 elements)
    addq    $32, %r12
    addq    $32, %r13

    incq    %rcx
    jmp     .Lmain_loop

.Lremainder:
    # Scalar remainder loop
    # Use original pointers: reset to a and counts
    movq    %rsi, %r12          # %r12 = a
    movq    %rdx, %r13          # %r13 = counts

    # start index = n4 * 4
    movq    %r14, %rax
    shlq    $2, %rax            # %rax = start_idx = n4*4

    # Advance pointers to start_idx
    leaq    (%r12,%rax,8), %r12
    leaq    (%r13,%rax,8), %r13

    xorq    %rcx, %rcx          # j = 0
.Lrem_loop:
    cmpq    %r15, %rcx
    jge     .Ldone

    movq    (%r12), %r8
    popcnt  %r8, %r8
    movq    %r8, (%r13)

    addq    $8, %r12
    addq    $8, %r13

    incq    %rcx
    jmp     .Lrem_loop

.Ldone:
    vzeroupper
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount
