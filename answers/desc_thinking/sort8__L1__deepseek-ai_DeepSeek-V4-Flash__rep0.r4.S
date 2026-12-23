    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// rdi = n, rsi = a
sort8:
    pushq   %rbx
    pushq   %rbp
    
    // rcx = number of groups
    movq    %rdi, %rcx
    shrq    $3, %rcx
    
    // Use xmm registers for sorting
.Lgroup_loop:
    testq   %rcx, %rcx
    jz      .Ldone
    
    // Load 8 elements into xmm0 and xmm1 (4 each)
    movdqu  (%rsi), %xmm0
    movdqu  16(%rsi), %xmm1
    movdqu  32(%rsi), %xmm2
    movdqu  48(%rsi), %xmm3
    
    // Sort each pair of 4 elements using sorting network
    // We'll treat each 128-bit register as 2 longs
    
    // Sort within xmm0: elements 0,1
    movdqa  %xmm0, %xmm4
    pminuq  %xmm0, %xmm4   // min
    pmaxuq  %xmm0, %xmm0   // max (won't work for signed, so use manual)
    
    // Manual min/max for signed 64-bit
    // Element 0 vs 1 in xmm0
    movq    %xmm0, %rax
    movq    %xmm0, %rdx
    shrq    $32, %rdx      // not correct for 64-bit
    // Instead extract elements
    movq    %xmm0, %rbx
    movq    %xmm0, %rbp
    sarq    $32, %rbp      // not correct either
    // Let's do it with registers properly
    
    // Extract all 8 elements to registers
    movq    (%rsi), %r8
    movq    8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15
    
    // Sorting network with min/max using conditional moves
    // Compare and swap each pair
    
    // Step 1: Sort (0,1), (2,3), (4,5), (6,7)
    cmpq    %r9, %r8
    cmovgq  %r9, %rax
    cmovgq  %r8, %r9
    cmovgq  %rax, %r8    // r8 = min, r9 = max
    
    // Fix: need to use temp for swap
    movq    %r8, %rax
    cmpq    %r9, %rax
    cmovgq  %r9, %rax
    cmovgq  %r8, %r9
    movq    %rax, %r8
    
    movq    %r10, %rax
    cmpq    %r11, %rax
    cmovgq  %r11, %rax
    cmovgq  %r10, %r11
    movq    %rax, %r10
    
    movq    %r12, %rax
    cmpq    %r13, %rax
    cmovgq  %r13, %rax
    cmovgq  %r12, %r13
    movq    %rax, %r12
    
    movq    %r14, %rax
    cmpq    %r15, %rax
    cmovgq  %r15, %rax
    cmovgq  %r14, %r15
    movq    %rax, %r14
    
    // Step 2: Sort (0,2), (1,3), (4,6), (5,7)
    movq    %r8, %rax
    cmpq    %r10, %rax
    cmovgq  %r10, %rax
    cmovgq  %r8, %r10
    movq    %rax, %r8
    
    movq    %r9, %rax
    cmpq    %r11, %rax
    cmovgq  %r11, %rax
    cmovgq  %r9, %r11
    movq    %rax, %r9
    
    movq    %r12, %rax
    cmpq    %r14, %rax
    cmovgq  %r14, %rax
    cmovgq  %r12, %r14
    movq    %rax, %r12
    
    movq    %r13, %rax
    cmpq    %r15, %rax
    cmovgq  %r15, %rax
    cmovgq  %r13, %r15
    movq    %rax, %r13
    
    // Step 3: Sort (0,4), (1,5), (2,6), (3,7)
    movq    %r8, %rax
    cmpq    %r12, %rax
    cmovgq  %r12, %rax
    cmovgq  %r8, %r12
    movq    %rax, %r8
    
    movq    %r9, %rax
    cmpq    %r13, %rax
    cmovgq  %r13, %rax
    cmovgq  %r9, %r13
    movq    %rax, %r9
    
    movq    %r10, %rax
    cmpq    %r14, %rax
    cmovgq  %r14, %rax
    cmovgq  %r10, %r14
    movq    %rax, %r10
    
    movq    %r11, %rax
    cmpq    %r15, %rax
    cmovgq  %r15, %rax
    cmovgq  %r11, %r15
    movq    %rax, %r11
    
    // Step 4: Sort (1,2), (3,4), (5,6)
    movq    %r9, %rax
    cmpq    %r10, %rax
    cmovgq  %r10, %rax
    cmovgq  %r9, %r10
    movq    %rax, %r9
    
    movq    %r11, %rax
    cmpq    %r12, %rax
    cmovgq  %r12, %rax
    cmovgq  %r11, %r12
    movq    %rax, %r11
    
    movq    %r13, %rax
    cmpq    %r14, %rax
    cmovgq  %r14, %rax
    cmovgq  %r13, %r14
    movq    %rax, %r13
    
    // Step 5: Decide final (2,3)
    movq    %r10, %rax
    cmpq    %r11, %rax
    cmovgq  %r11, %rax
    cmovgq  %r10, %r11
    movq    %rax, %r10
    
    // Store sorted results
    movq    %r8, (%rsi)
    movq    %r9, 8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %r12, 32(%rsi)
    movq    %r13, 40(%rsi)
    movq    %r14, 48(%rsi)
    movq    %r15, 56(%rsi)
    
    addq    $64, %rsi
    decq    %rcx
    jmp     .Lgroup_loop
    
.Ldone:
    popq    %rbp
    popq    %rbx
    ret

.size sort8, .-sort8
