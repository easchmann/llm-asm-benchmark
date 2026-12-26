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

    // Make a copy of the loaded values for comparison purposes
    // Use rcx and rsi as scratch (save rsi first)
    pushq %rsi
    movq %r11, %rsi         // rsi = value0
    movq %r13, %rcx         // rcx = value2

    // Compare-exchange (0,1): r11, r12
    cmpq %r12, %r11
    jle .Lskip01
    xchgq %r11, %r12
.Lskip01:

    // Compare-exchange (2,3): r13, r14
    cmpq %r14, %r13
    jle .Lskip23
    xchgq %r13, %r14
.Lskip23:

    // Compare-exchange (4,5): r15, rbx
    cmpq %rbx, %r15
    jle .Lskip45
    xchgq %r15, %rbx
.Lskip45:

    // Compare-exchange (6,7): rbp, rdx
    cmpq %rdx, %rbp
    jle .Lskip67
    xchgq %rbp, %rdx
.Lskip67:

    // Compare-exchange (0,2): r11, r13
    cmpq %r13, %r11
    jle .Lskip02
    xchgq %r11, %r13
.Lskip02:

    // Compare-exchange (1,3): r12, r14
    cmpq %r14, %r12
    jle .Lskip13
    xchgq %r12, %r14
.Lskip13:

    // Compare-exchange (4,6): r15, rbp
    cmpq %rbp, %r15
    jle .Lskip46
    xchgq %r15, %rbp
.Lskip46:

    // Compare-exchange (5,7): rbx, rdx
    cmpq %rdx, %rbx
    jle .Lskip57
    xchgq %rbx, %rdx
.Lskip57:

    // Compare-exchange (2,4): r13, r15
    cmpq %r15, %r13
    jle .Lskip24
    xchgq %r13, %r15
.Lskip24:

    // Compare-exchange (3,5): r14, rbx
    cmpq %rbx, %r14
    jle .Lskip35
    xchgq %r14, %rbx
.Lskip35:

    // Compare-exchange (1,4): r12, r15
    cmpq %r15, %r12
    jle .Lskip14
    xchgq %r12, %r15
.Lskip14:

    // Compare-exchange (3,6): r14, rbp
    cmpq %rbp, %r14
    jle .Lskip36
    xchgq %r14, %rbp
.Lskip36:

    // Compare-exchange (0,1): r11, r12
    cmpq %r12, %r11
    jle .Lskip01b
    xchgq %r11, %r12
.Lskip01b:

    // Compare-exchange (2,3): r13, r14
    cmpq %r14, %r13
    jle .Lskip23b
    xchgq %r13, %r14
.Lskip23b:

    // Compare-exchange (4,5): r15, rbx
    cmpq %rbx, %r15
    jle .Lskip45b
    xchgq %r15, %rbx
.Lskip45b:

    // Compare-exchange (6,7): rbp, rdx
    cmpq %rdx, %rbp
    jle .Lskip67b
    xchgq %rbp, %rdx
.Lskip67b:

    // Store sorted values back
    movq %r11, (%r10)
    movq %r12, 8(%r10)
    movq %r13, 16(%r10)
    movq %r14, 24(%r10)
    movq %r15, 32(%r10)
    movq %rbx, 40(%r10)
    movq %rbp, 48(%r10)
    movq %rdx, 56(%r10)

    // Restore rsi (pointer to array)
    popq %rsi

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
