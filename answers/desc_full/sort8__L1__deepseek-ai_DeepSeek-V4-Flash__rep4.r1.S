    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// n is a positive multiple of 8
// sorts each group of 8 into ascending order

sort8:
    // Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // rdi = n (count), rsi = a (array pointer)
    movq %rdi, %r8          // r8 = total elements
    shrq $3, %r8            // r8 = number of groups (n/8)
    testq %r8, %r8
    jz .Ldone               // if zero groups, exit

    xorl %r9d, %r9d         // group index = 0

.Lgroup_loop:
    // Compute pointer to this group: a + 64*group_index
    movq %r9, %rax
    shlq $6, %rax           // 64 * group_index
    addq %rsi, %rax
    movq %rax, %r10

    // Load 8 longs into registers
    movq (%r10), %r11       // a[0]
    movq 8(%r10), %r12      // a[1]
    movq 16(%r10), %r13     // a[2]
    movq 24(%r10), %r14     // a[3]
    movq 32(%r10), %r15     // a[4]
    movq 40(%r10), %rbx     // a[5]
    movq 48(%r10), %rbp     // a[6]
    movq 56(%r10), %rdx     // a[7]

    // Sorting network for 8 elements using cmov (branchless)
    // Network: (0,1),(2,3),(4,5),(6,7),(0,2),(1,3),(4,6),(5,7),
    //          (2,4),(3,5),(1,4),(3,6),(0,1),(2,3),(4,5),(6,7)

    // Compare-exchange (0,1): r11, r12
    cmpq %r12, %r11
    cmovgq %r12, %rax
    cmovgq %r11, %r12
    movq %rax, %r11

    // Compare-exchange (2,3): r13, r14
    cmpq %r14, %r13
    cmovgq %r14, %rax
    cmovgq %r13, %r14
    movq %rax, %r13

    // Compare-exchange (4,5): r15, rbx
    cmpq %rbx, %r15
    cmovgq %rbx, %rax
    cmovgq %r15, %rbx
    movq %rax, %r15

    // Compare-exchange (6,7): rbp, rdx
    cmpq %rdx, %rbp
    cmovgq %rdx, %rax
    cmovgq %rbp, %rdx
    movq %rax, %rbp

    // Compare-exchange (0,2): r11, r13
    cmpq %r13, %r11
    cmovgq %r13, %rax
    cmovgq %r11, %r13
    movq %rax, %r11

    // Compare-exchange (1,3): r12, r14
    cmpq %r14, %r12
    cmovgq %r14, %rax
    cmovgq %r12, %r14
    movq %rax, %r12

    // Compare-exchange (4,6): r15, rbp
    cmpq %rbp, %r15
    cmovgq %rbp, %rax
    cmovgq %r15, %rbp
    movq %rax, %r15

    // Compare-exchange (5,7): rbx, rdx
    cmpq %rdx, %rbx
    cmovgq %rdx, %rax
    cmovgq %rbx, %rdx
    movq %rax, %rbx

    // Compare-exchange (2,4): r13, r15
    cmpq %r15, %r13
    cmovgq %r15, %rax
    cmovgq %r13, %r15
    movq %rax, %r13

    // Compare-exchange (3,5): r14, rbx
    cmpq %rbx, %r14
    cmovgq %rbx, %rax
    cmovgq %r14, %rbx
    movq %rax, %r14

    // Compare-exchange (1,4): r12, r15
    cmpq %r15, %r12
    cmovgq %r15, %rax
    cmovgq %r12, %r15
    movq %rax, %r12

    // Compare-exchange (3,6): r14, rbp
    cmpq %rbp, %r14
    cmovgq %rbp, %rax
    cmovgq %r14, %rbp
    movq %rax, %r14

    // Compare-exchange (0,1): r11, r12
    cmpq %r12, %r11
    cmovgq %r12, %rax
    cmovgq %r11, %r12
    movq %rax, %r11

    // Compare-exchange (2,3): r13, r14
    cmpq %r14, %r13
    cmovgq %r14, %rax
    cmovgq %r13, %r14
    movq %rax, %r13

    // Compare-exchange (4,5): r15, rbx
    cmpq %rbx, %r15
    cmovgq %rbx, %rax
    cmovgq %r15, %rbx
    movq %rax, %r15

    // Compare-exchange (6,7): rbp, rdx
    cmpq %rdx, %rbp
    cmovgq %rdx, %rax
    cmovgq %rbp, %rdx
    movq %rax, %rbp

    // Store sorted values back
    movq %r11, (%r10)
    movq %r12, 8(%r10)
    movq %r13, 16(%r10)
    movq %r14, 24(%r10)
    movq %r15, 32(%r10)
    movq %rbx, 40(%r10)
    movq %rbp, 48(%r10)
    movq %rdx, 56(%r10)

    // Next group
    incq %r9
    decq %r8
    jnz .Lgroup_loop

.Ldone:
    // Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size sort8, .-sort8
