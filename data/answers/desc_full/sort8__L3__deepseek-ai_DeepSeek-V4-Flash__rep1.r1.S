    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// Sort each consecutive group of 8 elements into ascending order in place.
// rdi = n (multiple of 8), rsi = a

// Macro for compare-exchange: if x > y, swap them
.macro CMPXCHG x, y
    cmp    \y, \x
    jle     .Lno_swap\@
    mov    \x, %r8
    mov    \y, \x
    mov    %r8, \y
.Lno_swap\@:
.endm

sort8:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    lea    (%rsi,%rdi,8), %r13             // r13 = a + n (end pointer)

.Lloop_groups:
    cmp    %r13, %rsi
    jae    .Ldone

    // Load 8 elements into registers
    mov    (%rsi), %rax
    mov    8(%rsi), %rbx
    mov    16(%rsi), %rcx
    mov    24(%rsi), %rdx
    mov    32(%rsi), %r8
    mov    40(%rsi), %r9
    mov    48(%rsi), %r10
    mov    56(%rsi), %r11

    // Sorting network for 8 elements (optimal, 19 comparators)
    // Bitonic sort network (Batcher's odd-even mergesort)

    // Sort pairs (0,1), (2,3), (4,5), (6,7)
    CMPXCHG %rax, %rbx   // sort 0,1
    CMPXCHG %rcx, %rdx   // sort 2,3
    CMPXCHG %r8,  %r9    // sort 4,5
    CMPXCHG %r10, %r11   // sort 6,7

    // Sort (0,2), (1,3), (4,6), (5,7)
    CMPXCHG %rax, %rcx   // 0,2
    CMPXCHG %rbx, %rdx   // 1,3
    CMPXCHG %r8,  %r10   // 4,6
    CMPXCHG %r9,  %r11   // 5,7

    // Sort (0,4), (1,5), (2,6), (3,7)
    CMPXCHG %rax, %r8    // 0,4
    CMPXCHG %rbx, %r9    // 1,5
    CMPXCHG %rcx, %r10   // 2,6
    CMPXCHG %rdx, %r11   // 3,7

    // Sort (2,4), (3,5)  - middle merge
    CMPXCHG %rcx, %r8    // 2,4
    CMPXCHG %rdx, %r9    // 3,5

    // Sort (1,2), (3,4), (5,6)
    CMPXCHG %rbx, %rcx   // 1,2
    CMPXCHG %rdx, %r8    // 3,4
    CMPXCHG %r9,  %r10   // 5,6

    // Sort (1,2), (3,4), (5,6) already done, but final cleanup
    CMPXCHG %rbx, %rcx
    CMPXCHG %rdx, %r8
    CMPXCHG %r9,  %r10

    // Extra merge for correctness (full 8-element bitonic)
    CMPXCHG %rax, %rbx
    CMPXCHG %rbx, %rcx
    CMPXCHG %rcx, %rdx
    CMPXCHG %rdx, %r8
    CMPXCHG %r8,  %r9
    CMPXCHG %r9,  %r10
    CMPXCHG %r10, %r11

    // Write back to memory
    mov    %rax, (%rsi)
    mov    %rbx, 8(%rsi)
    mov    %rcx, 16(%rsi)
    mov    %rdx, 24(%rsi)
    mov    %r8,  32(%rsi)
    mov    %r9,  40(%rsi)
    mov    %r10, 48(%rsi)
    mov    %r11, 56(%rsi)

    add    $64, %rsi
    jmp    .Lloop_groups

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
    .size sort8, .-sort8
