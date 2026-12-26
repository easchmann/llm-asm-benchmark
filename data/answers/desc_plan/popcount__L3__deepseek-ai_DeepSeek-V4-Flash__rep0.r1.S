    .text
    .globl popcount
    .type popcount, @function
popcount:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $40, %rsp           # allocate 32 bytes for vector buffer + alignment

    # rdi = n, rsi = a, rdx = counts
    movq %rdi, %rcx         # rcx = n
    movq %rsi, %r8          # r8 = a
    movq %rdx, %r9          # r9 = counts

    # Compute number of 4-element groups and remainder
    movq %rcx, %r11
    shrq $2, %rcx           # rcx = n/4 (vector iterations)
    andq $3, %r11           # r11 = n%4 (remainder)

    # Loop over 4-element groups
    testq %rcx, %rcx
    jz .Lremainder

.Lvector_loop:
    vmovdqu (%r8), %ymm0    # load 4 unsigned longs
    vmovdqu %ymm0, (%rsp)   # store to stack buffer

    # Process each 64-bit word
    movq (%rsp), %r10
    popcnt %r10, %r10
    movq %r10, (%r9)

    movq 8(%rsp), %r10
    popcnt %r10, %r10
    movq %r10, 8(%r9)

    movq 16(%rsp), %r10
    popcnt %r10, %r10
    movq %r10, 16(%r9)

    movq 24(%rsp), %r10
    popcnt %r10, %r10
    movq %r10, 24(%r9)

    addq $32, %r8
    addq $32, %r9
    decq %rcx
    jnz .Lvector_loop

.Lremainder:
    testq %r11, %r11
    jz .Ldone

.Lremainder_loop:
    movq (%r8), %r10
    popcnt %r10, %r10
    movq %r10, (%r9)
    addq $8, %r8
    addq $8, %r9
    decq %r11
    jnz .Lremainder_loop

.Ldone:
    vzeroupper
    addq $40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size popcount, .-popcount
