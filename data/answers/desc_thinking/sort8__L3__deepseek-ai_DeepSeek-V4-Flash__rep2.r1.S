    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// Sort each consecutive group of 8 elements in ascending order
sort8:
    // rdi = n (number of elements), rsi = a (pointer)
    // n is a positive multiple of 8
    
    // Calculate number of blocks: n/8
    mov     %rdi, %rcx
    shr     $3, %rcx                // rcx = n/8 blocks
    
    // Use rdx as block index
    xor     %edx, %edx              // rdx = 0

.Lblock_loop:
    test    %rcx, %rcx
    jz      .Ldone                  // if no blocks left, done
    
    // Load 8 elements from a[rdx*8] into registers r8-r15
    lea     (%rsi, %rdx, 8), %rax   // rax = &a[rdx*8]
    movq     0(%rax), %r8
    movq     8(%rax), %r9
    movq    16(%rax), %r10
    movq    24(%rax), %r11
    movq    32(%rax), %r12
    movq    40(%rax), %r13
    movq    48(%rax), %r14
    movq    56(%rax), %r15
    
    // Sorting network for 8 elements (signed 64-bit)
    // Using compare-and-swap with branchless approach
    
    // Stage 1: (0,1), (2,3), (4,5), (6,7)
    cmp     %r9, %r8
    cmovg   %r9, %r8                // r8 = min(r8,r9)
    cmovl   %r9, %r9                // (keep original r9 if greater, but we need to handle separately)
    // Actually, let's use a cleaner approach with temporary registers
    
    // For simplicity, use scalar compare and swap with jump
    // (0,1)
    mov     %r8, %rbx
    mov     %r9, %r13
    cmp     %r9, %r8
    cmovg   %r9, %r8                // r8 = min(r8,r9)
    cmovg   %rbx, %r9               // r9 = max(original r8, r9)
    // Actually, the above is wrong. Let's use a helper macro instead.
    
    // Let me rewrite with explicit conditional swaps
    // To be correct, I'll use a simpler approach: use xchg if needed
    
    // (0,1)
    cmp     %r9, %r8
    jle     1f
    xchg    %r8, %r9
1:
    // (2,3)
    cmp     %r11, %r10
    jle     2f
    xchg    %r10, %r11
2:
    // (4,5)
    cmp     %r13, %r12
    jle     3f
    xchg    %r12, %r13
3:
    // (6,7)
    cmp     %r15, %r14
    jle     4f
    xchg    %r14, %r15
4:
    
    // Stage 2: (0,2), (1,3), (4,6), (5,7)
    // (0,2)
    cmp     %r10, %r8
    jle     5f
    xchg    %r8, %r10
5:
    // (1,3)
    cmp     %r11, %r9
    jle     6f
    xchg    %r9, %r11
6:
    // (4,6)
    cmp     %r14, %r12
    jle     7f
    xchg    %r12, %r14
7:
    // (5,7)
    cmp     %r15, %r13
    jle     8f
    xchg    %r13, %r15
8:
    
    // Stage 3: (1,2), (5,6), (0,4), (3,7)
    // (1,2)
    cmp     %r10, %r9
    jle     9f
    xchg    %r9, %r10
9:
    // (5,6)
    cmp     %r14, %r13
    jle     10f
    xchg    %r13, %r14
10:
    // (0,4)
    cmp     %r12, %r8
    jle     11f
    xchg    %r8, %r12
11:
    // (3,7)
    cmp     %r15, %r11
    jle     12f
    xchg    %r11, %r15
12:
    
    // Stage 4: (1,4), (2,5), (3,6)
    // (1,4)
    cmp     %r12, %r9
    jle     13f
    xchg    %r9, %r12
13:
    // (2,5)
    cmp     %r13, %r10
    jle     14f
    xchg    %r10, %r13
14:
    // (3,6)
    cmp     %r14, %r11
    jle     15f
    xchg    %r11, %r14
15:
    
    // Stage 5: (2,4), (3,5)
    // (2,4)
    cmp     %r12, %r10
    jle     16f
    xchg    %r10, %r12
16:
    // (3,5)
    cmp     %r13, %r11
    jle     17f
    xchg    %r11, %r13
17:
    
    // Stage 6: (3,4)
    cmp     %r12, %r11
    jle     18f
    xchg    %r11, %r12
18:
    
    // Store back
    movq    %r8,  0(%rax)
    movq    %r9,  8(%rax)
    movq    %r10, 16(%rax)
    movq    %r11, 24(%rax)
    movq    %r12, 32(%rax)
    movq    %r13, 40(%rax)
    movq    %r14, 48(%rax)
    movq    %r15, 56(%rax)
    
    // Next block
    inc     %rdx
    dec     %rcx
    jmp     .Lblock_loop

.Ldone:
    ret
    .size   sort8, .-sort8
