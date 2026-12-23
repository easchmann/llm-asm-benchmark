    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    // rdi = n, rsi = a, rdx = out
    xorl %r8d, %r8d          // total = 0
    movq %rdi, %rcx           // rcx = n (loop counter)

    .p2align 4
.Lloop:
    cmpq $2, %rcx
    jb .Ltail

    // Load 2 longs from a
    movdqu (%rsi), %xmm0
    // Compute prefix within pair: [a0, a0+a1]
    movdqa %xmm0, %xmm1
    psrldq $8, %xmm1          // [0, a0]
    paddq %xmm1, %xmm0        // [a0, a0+a1]

    // Add global total to both lanes
    movq %r8, %xmm1
    punpcklqdq %xmm1, %xmm1   // [total, total]
    paddq %xmm1, %xmm0        // [total+a0, total+a0+a1]

    // Store result
    movdqu %xmm0, (%rdx)

    // Update total = high element of xmm0
    movhlps %xmm0, %xmm0      // low = high, high unchanged
    movq %xmm0, %r8

    // Advance pointers and counter
    addq $16, %rsi
    addq $16, %rdx
    subq $2, %rcx
    jmp .Lloop

.Ltail:
    cmpq $1, %rcx
    jne .Ldone
    // Process the last element
    movq (%rsi), %rax
    addq %r8, %rax
    movq %rax, (%rdx)

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
