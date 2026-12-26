    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// Sort each consecutive group of 8 elements into ascending order in place.

sort8:
    // rdi = n (must be multiple of 8)
    // rsi = a

    // rbx will be the group index base pointer
    push   %rbx
    push   %r12
    push   %r13
    push   %r14

    xor    %eax, %eax                      // i = 0
    lea    (%rsi,%rdi,8), %r13             // r13 = a + n (end pointer)

.Lloop_groups:
    cmp    %r13, %rsi
    jae    .Ldone

    // Load the 8 longs into memory for sorting - we'll use registers
    mov    (%rsi), %rax                    // a[0]
    mov    8(%rsi), %rbx                   // a[1]
    mov    16(%rsi), %rcx                  // a[2]
    mov    24(%rsi), %rdx                  // a[3]
    mov    32(%rsi), %r8                   // a[4]
    mov    40(%rsi), %r9                   // a[5]
    mov    48(%rsi), %r10                  // a[6]
    mov    56(%rsi), %r11                  // a[7]

    // Simple 8-element sorting network (Batcher or bitonic)
    // We'll implement a compar-exchanger network.
    // For 8 elements, 19 comparators.

    // Layer 1
    cmp    %rbx, %rax
    cmovg  %rbx, %rax
    cmovg  %rcx, %rbx
    cmovg  %rdx, %rcx
    cmovg  %r8,  %rdx
    cmovg  %r9,  %r8
    cmovg  %r10, %r9
    cmovg  %r11, %r10

    // Layer 2 (pairs stride 2)
    cmp    %rcx, %rax
    cmovg  %rcx, %rax
    cmovg  %rdx, %rbx
    cmovg  %r8,  %rcx
    cmovg  %r9,  %rdx
    cmovg  %r10, %r8
    cmovg  %r11, %r9

    // Layer 3 (stride 4)
    cmp    %r8,  %rax
    cmovg  %r8,  %rax
    cmovg  %r9,  %rbx
    cmovg  %r10, %rcx
    cmovg  %r11, %rdx
    cmovg  %r10, %r8
    cmovg  %r11, %r9

    // Layer 4 (odd-even)
    cmp    %rbx, %rax
    cmovg  %rbx, %rax
    cmovg  %rcx, %rbx
    cmovg  %rdx, %rcx
    cmovg  %r8,  %rdx
    cmovg  %r9,  %r8
    cmovg  %r10, %r9
    cmovg  %r11, %r10

    // Layer 5 (stride 2 again)
    cmp    %rcx, %rax
    cmovg  %rcx, %rax
    cmovg  %rdx, %rbx
    cmovg  %r8,  %rcx
    cmovg  %r9,  %rdx
    cmovg  %r10, %r8
    cmovg  %r11, %r9

    // Layer 6 (adjacent)
    cmp    %rbx, %rax
    cmovg  %rbx, %rax
    cmovg  %rcx, %rbx
    cmovg  %rdx, %rcx
    cmovg  %r8,  %rdx
    cmovg  %r9,  %r8
    cmovg  %r10, %r9
    cmovg  %r11, %r10

    // Now write back to memory
    mov    %rax, (%rsi)
    mov    %rbx, 8(%rsi)
    mov    %rcx, 16(%rsi)
    mov    %rdx, 24(%rsi)
    mov    %r8,  32(%rsi)
    mov    %r9,  40(%rsi)
    mov    %r10, 48(%rsi)
    mov    %r11, 56(%rsi)

    add    $64, %rsi                      // move to next group
    add    $8, %eax                        // not used for loop condition, but could be
    jmp    .Lloop_groups

.Ldone:
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
    .size sort8, .-sort8
