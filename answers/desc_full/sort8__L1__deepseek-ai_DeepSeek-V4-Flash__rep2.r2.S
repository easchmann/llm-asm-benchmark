    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// n is a positive multiple of 8, sorts each block of 8 longs in ascending order.
sort8:
    // Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    // rdi = n, rsi = a
    movq %rdi, %r10            // r10 = n (number of elements)
    shrq $3, %r10              // r10 = number of groups (n/8)
    testq %r10, %r10
    jz .Ldone                  // safety if n==0
    
    xorl %r8d, %r8d            // group index = 0

.Lgroup_loop:
    // compute group pointer: r9 = a + group*64
    movq %rsi, %r9
    movq %r8, %r11
    shlq $6, %r11              // group*64
    addq %r11, %r9             // r9 = &a[group*8]
    
    // Load 8 longs into scalar registers
    movq (%r9), %rax
    movq 8(%r9), %rbx
    movq 16(%r9), %rcx
    movq 24(%r9), %rdx
    movq 32(%r9), %r12
    movq 40(%r9), %r13
    movq 48(%r9), %r14
    movq 56(%r9), %r15
    
    // Sorting network for 8 elements (Batcher's odd-even mergesort)
    // Compare and swap pairs
    
    // Phase 1: compare and swap (0,1), (2,3), (4,5), (6,7)
    cmpq %rax, %rbx
    jle 1f
    xchgq %rax, %rbx
1:
    cmpq %rcx, %rdx
    jle 2f
    xchgq %rcx, %rdx
2:
    cmpq %r12, %r13
    jle 3f
    xchgq %r12, %r13
3:
    cmpq %r14, %r15
    jle 4f
    xchgq %r14, %r15
4:
    
    // Phase 2: compare and swap (0,2), (1,3), (4,6), (5,7)
    cmpq %rax, %rcx
    jle 5f
    xchgq %rax, %rcx
5:
    cmpq %rbx, %rdx
    jle 6f
    xchgq %rbx, %rdx
6:
    cmpq %r12, %r14
    jle 7f
    xchgq %r12, %r14
7:
    cmpq %r13, %r15
    jle 8f
    xchgq %r13, %r15
8:
    
    // Phase 3: compare and swap (0,4), (1,5), (2,6), (3,7)  
    cmpq %rax, %r12
    jle 9f
    xchgq %rax, %r12
9:
    cmpq %rbx, %r13
    jle 10f
    xchgq %rbx, %r13
10:
    cmpq %rcx, %r14
    jle 11f
    xchgq %rcx, %r14
11:
    cmpq %rdx, %r15
    jle 12f
    xchgq %rdx, %r15
12:
    
    // Phase 4: compare and swap (0,2), (1,3), (4,6), (5,7) again
    cmpq %rax, %rcx
    jle 13f
    xchgq %rax, %rcx
13:
    cmpq %rbx, %rdx
    jle 14f
    xchgq %rbx, %rdx
14:
    cmpq %r12, %r14
    jle 15f
    xchgq %r12, %r14
15:
    cmpq %r13, %r15
    jle 16f
    xchgq %r13, %r15
16:
    
    // Phase 5: compare and swap (0,1), (2,3), (4,5), (6,7) final pass
    cmpq %rax, %rbx
    jle 17f
    xchgq %rax, %rbx
17:
    cmpq %rcx, %rdx
    jle 18f
    xchgq %rcx, %rdx
18:
    cmpq %r12, %r13
    jle 19f
    xchgq %r12, %r13
19:
    cmpq %r14, %r15
    jle 20f
    xchgq %r14, %r15
20:
    
    // Phase 6: final compare and swap (1,2), (3,4), (5,6)  
    cmpq %rbx, %rcx
    jle 21f
    xchgq %rbx, %rcx
21:
    cmpq %rdx, %r12
    jle 22f
    xchgq %rdx, %r12
22:
    cmpq %r13, %r14
    jle 23f
    xchgq %r13, %r14
23:
    
    // Store back
    movq %rax, (%r9)
    movq %rbx, 8(%r9)
    movq %rcx, 16(%r9)
    movq %rdx, 24(%r9)
    movq %r12, 32(%r9)
    movq %r13, 40(%r9)
    movq %r14, 48(%r9)
    movq %r15, 56(%r9)
    
    // Next group
    incq %r8
    cmpq %r10, %r8
    jl .Lgroup_loop
    jmp .Ldone

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size sort8, .-sort8
