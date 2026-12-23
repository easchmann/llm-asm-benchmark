    .text
    .globl prefix_sum
    .type prefix_sum, @function
    .p2align 4

prefix_sum:
    // rdi = n, rsi = a, rdx = out
    movq    %rdi, %r8           // r8 = remaining element count
    xorq    %r9, %r9            // r9 = running_sum = 0
    movq    %rsi, %r10          // r10 = ptr to current element in a
    movq    %rdx, %r11          // r11 = ptr to current element in out

.Lmain_loop:
    cmpq    $4, %r8
    jl      .Ltail

    // Prefetch next cache line of input
    prefetcht0 64(%r10)

    // Load 4 elements
    movq    0(%r10), %rdi       // a[0]
    movq    8(%r10), %rsi       // a[1]
    movq    16(%r10), %rdx      // a[2]
    movq    24(%r10), %rcx      // a[3]

    // Inclusive prefix within block (3 dependent adds on critical path)
    addq    %rdi, %rsi          // rsi = a0+a1
    addq    %rsi, %rdx          // rdx = a0+a1+a2
    addq    %rdx, %rcx          // rcx = a0+a1+a2+a3

    // Add running sum to all four (independent, overlaps with above)
    addq    %r9, %rdi
    addq    %r9, %rsi
    addq    %r9, %rdx
    addq    %r9, %rcx

    // Store results
    movq    %rdi, 0(%r11)
    movq    %rsi, 8(%r11)
    movq    %rdx, 16(%r11)
    movq    %rcx, 24(%r11)

    // Update running sum to the block total
    movq    %rcx, %r9

    // Advance pointers and decrement
    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %r8

    jmp     .Lmain_loop

.Ltail:
    testq   %r8, %r8
    je      .Ldone

.Ltail_loop:
    movq    (%r10), %rdi
    addq    %r9, %rdi
    movq    %rdi, (%r11)
    movq    %rdi, %r9
    addq    $8, %r10
    addq    $8, %r11
    decq    %r8
    jne     .Ltail_loop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
