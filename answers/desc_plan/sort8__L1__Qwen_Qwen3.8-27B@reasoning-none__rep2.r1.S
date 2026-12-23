    .section .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    # r12 = end pointer (a + n*8)
    
    # Save registers we will use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = a + n * 8
    # n is in rdi. We want to multiply by 8 (bytes per long).
    # leaq 8(%rdi, %rdi), %rax -> 9*n? No.
    # We want n * 8.
    # shld is one way, or just lea with scaling.
    # r12 = rsi + rdi * 8
    movq    %rdi, %r12
    shlq    $3, %r12       # r12 = n * 8
    leaq    (%rsi, %r12), %r12  # r12 = a + n*8

.Lloop:
    cmpq    %r12, %rsi
    je      .Ldone

    # Load 8 longs
    # We will use scalar registers for the sort network to avoid the complexity of SIMD swapping/merging described in the plan's struggles.
    # Load into r13, r14, r15, rbp, and we need 4 more.
    # Let's use rax, rcx, rdx, r8, r9, r10, r11, r12? No r12 is end ptr.
    # We have: rax, rcx, rdx, r8, r9, r10, r11. That's 7.
    # We need 8 values.
    # We can store one in memory (stack) or use r13/r14/r15/rbp as well.
    # Let's use:
    # r13, r14, r15, rbp, rax, rcx, rdx, r8
    # We have r9, r10, r11 free if needed, but let's stick to these 8.
    # Note: r12 is the end pointer, preserved.

    movq    0(%rsi),  %r13   # a[0]
    movq    8(%rsi),  %r14   # a[1]
    movq    16(%rsi), %r15   # a[2]
    movq    24(%rsi), %rbp   # a[3]
    movq    32(%rsi), %rax   # a[4]
    movq    40(%rsi), %rcx   # a[5]
    movq    48(%rsi), %rdx   # a[6]
    movq    56(%rsi), %r8    # a[7]

    # Bitonic Sort Network for 8 elements
    # Registers:
    # e0 = r13
    # e1 = r14
    # e2 = r15
    # e3 = rbp
    # e4 = rax
    # e5 = rcx
    # e6 = rdx
    # e7 = r8

    # Helper macro in mind: cmp_swap(A, B)
    # If A > B, swap A and B.
    # cmpq B, A; cmovg B, tmp; movq A, B; movq tmp, A -- needs temp register.
    # We can use a free register for temp. r9, r10, r11 are available.
    # Let's use r9 as a temporary swap register.

    # Stage 1: Sort pairs (0,1), (2,3), (4,5), (6,7)
    
    # (0,1) : r13, r14
    cmpq    %r14, %r13
    movq    %r13, %r9
    cmovg   %r14, %r13
    cmovg   %r9,  %r14

    # (2,3) : r15, rbp
    cmpq    %rbp, %r15
    movq    %r15, %r9
    cmovg   %rbp, %r15
    cmovg   %r9,  %rbp

    # (4,5) : rax, rcx
    cmpq    %rcx, %rax
    movq    %rax, %r9
    cmovg   %rcx, %rax
    cmovg   %r9,  %rcx

    # (6,7) : rdx, r8
    cmpq    %r8, %rdx
    movq    %rdx, %r9
    cmovg   %r8, %rdx
    cmovg   %r9,  %r8

    # Stage 2: Sort 4-elements (0,1,2,3) and (4,5,6,7)
    # Pattern: (0,2), (1,3) for first half; (4,6), (5,7) for second half
    
    # (0,2) : r13, r15
    cmpq    %r15, %r13
    movq    %r13, %r9
    cmovg   %r15, %r13
    cmovg   %r9,  %r15

    # (1,3) : r14, rbp
    cmpq    %rbp, %r14
    movq    %r14, %r9
    cmovg   %rbp, %r14
    cmovg   %r9,  %rbp

    # (4,6) : rax, rdx
    cmpq    %rdx, %rax
    movq    %rax, %r9
    cmovg   %rdx, %rax
    cmovg   %r9,  %rdx

    # (5,7) : rcx, r8
    cmpq    %r8, %rcx
    movq    %rcx, %r9
    cmovg   %r8, %rcx
    cmovg   %r9,  %r8

    # Now sort the remaining pairs in each 4-group: (0,1), (2,3) and (4,5), (6,7)
    
    # (0,1) : r13, r14
    cmpq    %r14, %r13
    movq    %r13, %r9
    cmovg   %r14, %r13
    cmovg   %r9,  %r14

    # (2,3) : r15, rbp
    cmpq    %rbp, %r15
    movq    %r15, %r9
    cmovg   %rbp, %r15
    cmovg   %r9,  %rbp

    # (4,5) : rax, rcx
    cmpq    %rcx, %rax
    movq    %rax, %r9
    cmovg   %rcx, %rax
    cmovg   %r9,  %rcx

    # (6,7) : rdx, r8
    cmpq    %r8, %rdx
    movq    %rdx, %r9
    cmovg   %r8, %rdx
    cmovg   %r9,  %r8

    # Now we have two sorted groups of 4: [r13, r14, r15, rbp] and [rax, rcx, rdx, r8]
    # Stage 3: Merge them.
    # Bitonic merge step: Compare (0,4), (1,5), (2,6), (3,7)
    
    # (0,4) : r13, rax
    cmpq    %rax, %r13
    movq    %r13, %r9
    cmovg   %rax, %r13
    cmovg   %r9,  %rax

    # (1,5) : r14, rcx
    cmpq    %rcx, %r14
    movq    %r14, %r9
    cmovg   %rcx, %r14
    cmovg   %r9,  %rcx

    # (2,6) : r15, rdx
    cmpq    %rdx, %r15
    movq    %r15, %r9
    cmovg   %rdx, %r15
    cmovg   %r9,  %rdx

    # (3,7) : rbp, r8
    cmpq    %r8, %rbp
    movq    %rbp, %r9
    cmovg   %r8, %rbp
    cmovg   %r9,  %r8

    # After this step, the smallest 4 are in the first group registers? 
    # No, the bitonic merge continues.
    # The standard bitonic merge for 8 after the above step:
    # We have sequences [e0, e1, e2, e3] and [e4, e5, e6, e7].
    # After comparing (0,4), (1,5), (2,6), (3,7), we need to sort the resulting bitonic sequences.
    # The next steps are typically:
    # (1,3) and (5,7)
    # (0,1) and (2,3) and (4,5) and (6,7)
    # (1,5)
    # (1,3)
    # (0,1)
    
    # Let's verify the network.
    # A common 8-element bitonic sort network is:
    # (0,1), (2,3), (4,5), (6,7)
    # (0,2), (1,3), (4,6), (5,7)
    # (0,1), (2,3), (4,5), (6,7)
    # (0,4), (1,5), (2,6), (3,7)
    # (1,3), (5,7)
    # (0,1), (2,3), (4,5), (6,7)
    # (1,5)
    # (1,3)
    # (0,1)
    
    # We are currently after step 4: (0,4), (1,5), (2,6), (3,7).
    
    # (1,3) : r14, rbp
    cmpq    %rbp, %r14
    movq    %r14, %r9
    cmovg   %rbp, %r14
    cmovg   %r9,  %rbp

    # (5,7) : rcx, r8
    cmpq    %r8, %rcx
    movq    %rcx, %r9
    cmovg   %r8, %rcx
    cmovg   %r9,  %r8

    # (0,1) : r13, r14
    cmpq    %r14, %r13
    movq    %r13, %r9
    cmovg   %r14, %r13
    cmovg   %r9,  %r14

    # (2,3) : r15, rbp
    cmpq    %rbp, %r15
    movq    %r15, %r9
    cmovg   %rbp, %r15
    cmovg   %r9,  %rbp

    # (4,5) : rax, rcx
    cmpq    %rcx, %rax
    movq    %rax, %r9
    cmovg   %rcx, %rax
    cmovg   %r9,  %rcx

    # (6,7) : rdx, r8
    cmpq    %r8, %rdx
    movq    %rdx, %r9
    cmovg   %r8, %rdx
    cmovg   %r9,  %r8

    # (1,5) : r14, rcx
    cmpq    %rcx, %r14
    movq    %r14, %r9
    cmovg   %rcx, %r14
    cmovg   %r9,  %rcx

    # (1,3) : r14, rbp
    cmpq    %rbp, %r14
    movq    %r14, %r9
    cmovg   %rbp, %r14
    cmovg   %r9,  %rbp

    # (0,1) : r13, r14
    cmpq    %r14, %r13
    movq    %r13, %r9
    cmovg   %r14, %r13
    cmovg   %r9,  %r14

    # Store results back
    movq    %r13, 0(%rsi)
    movq    %r14, 8(%rsi)
    movq    %r15, 16(%rsi)
    movq    %rbp, 24(%rsi)
    movq    %rax, 32(%rsi)
    movq    %rcx, 40(%rsi)
    movq    %rdx, 48(%rsi)
    movq    %r8,  56(%rsi)

    # Advance pointer
    addq    $64, %rsi
    jmp     .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size sort8, .-sort8
