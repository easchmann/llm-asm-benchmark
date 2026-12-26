    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    xor %ecx, %ecx               # i = 0

.Louter_loop:
    cmp %rdi, %rcx
    jge .Ldone

    # Load 8 values into registers
    mov (%rsi, %rcx, 8), %r8     # a0
    mov 8(%rsi, %rcx, 8), %r9    # a1
    mov 16(%rsi, %rcx, 8), %r10  # a2
    mov 24(%rsi, %rcx, 8), %r11  # a3
    mov 32(%rsi, %rcx, 8), %r12  # a4
    mov 40(%rsi, %rcx, 8), %r13  # a5
    mov 48(%rsi, %rcx, 8), %r14  # a6
    mov 56(%rsi, %rcx, 8), %r15  # a7

    # Sorting network for 8 elements (19 comparators)
    # Network is:
    # (0,1), (2,3), (4,5), (6,7)
    # (0,2), (1,3), (4,6), (5,7)
    # (0,4), (1,5), (2,6), (3,7)
    # (1,2), (5,6)
    # (0,1), (3,4), (2,3), (4,5)

    # We'll use a macro-like approach with registers rax, rbx as temporaries
    # Need to preserve rbx - we'll use push/pop at the end

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Pair (0,1): r8,r9
    mov %r8, %rax
    mov %r9, %rbx
    cmp %rbx, %rax
    jle .L01ok
    mov %rbx, %r8
    mov %rax, %r9
.L01ok:

    # Pair (2,3): r10,r11
    mov %r10, %rax
    mov %r11, %rbx
    cmp %rbx, %rax
    jle .L23ok
    mov %rbx, %r10
    mov %rax, %r11
.L23ok:

    # Pair (4,5): r12,r13
    mov %r12, %rax
    mov %r13, %rbx
    cmp %rbx, %rax
    jle .L45ok
    mov %rbx, %r12
    mov %rax, %r13
.L45ok:

    # Pair (6,7): r14,r15
    mov %r14, %rax
    mov %r15, %rbx
    cmp %rbx, %rax
    jle .L67ok
    mov %rbx, %r14
    mov %rax, %r15
.L67ok:

    # Pair (0,2): r8,r10
    mov %r8, %rax
    mov %r10, %rbx
    cmp %rbx, %rax
    jle .L02ok
    mov %rbx, %r8
    mov %rax, %r10
.L02ok:

    # Pair (1,3): r9,r11
    mov %r9, %rax
    mov %r11, %rbx
    cmp %rbx, %rax
    jle .L13ok
    mov %rbx, %r9
    mov %rax, %r11
.L13ok:

    # Pair (4,6): r12,r14
    mov %r12, %rax
    mov %r14, %rbx
    cmp %rbx, %rax
    jle .L46ok
    mov %rbx, %r12
    mov %rax, %r14
.L46ok:

    # Pair (5,7): r13,r15
    mov %r13, %rax
    mov %r15, %rbx
    cmp %rbx, %rax
    jle .L57ok
    mov %rbx, %r13
    mov %rax, %r15
.L57ok:

    # Pair (0,4): r8,r12
    mov %r8, %rax
    mov %r12, %rbx
    cmp %rbx, %rax
    jle .L04ok
    mov %rbx, %r8
    mov %rax, %r12
.L04ok:

    # Pair (1,5): r9,r13
    mov %r9, %rax
    mov %r13, %rbx
    cmp %rbx, %rax
    jle .L15ok
    mov %rbx, %r9
    mov %rax, %r13
.L15ok:

    # Pair (2,6): r10,r14
    mov %r10, %rax
    mov %r14, %rbx
    cmp %rbx, %rax
    jle .L26ok
    mov %rbx, %r10
    mov %rax, %r14
.L26ok:

    # Pair (3,7): r11,r15
    mov %r11, %rax
    mov %r15, %rbx
    cmp %rbx, %rax
    jle .L37ok
    mov %rbx, %r11
    mov %rax, %r15
.L37ok:

    # Pair (1,2): r9,r10
    mov %r9, %rax
    mov %r10, %rbx
    cmp %rbx, %rax
    jle .L12ok
    mov %rbx, %r9
    mov %rax, %r10
.L12ok:

    # Pair (5,6): r13,r14
    mov %r13, %rax
    mov %r14, %rbx
    cmp %rbx, %rax
    jle .L56ok
    mov %rbx, %r13
    mov %rax, %r14
.L56ok:

    # Pair (0,1) again: r8,r9
    mov %r8, %rax
    mov %r9, %rbx
    cmp %rbx, %rax
    jle .L01bok
    mov %rbx, %r8
    mov %rax, %r9
.L01bok:

    # Pair (3,4): r11,r12
    mov %r11, %rax
    mov %r12, %rbx
    cmp %rbx, %rax
    jle .L34ok
    mov %rbx, %r11
    mov %rax, %r12
.L34ok:

    # Pair (2,3): r10,r11
    mov %r10, %rax
    mov %r11, %rbx
    cmp %rbx, %rax
    jle .L23bok
    mov %rbx, %r10
    mov %rax, %r11
.L23bok:

    # Pair (4,5): r12,r13
    mov %r12, %rax
    mov %r13, %rbx
    cmp %rbx, %rax
    jle .L45bok
    mov %rbx, %r12
    mov %rax, %r13
.L45bok:

    # Store back
    mov %r8, (%rsi, %rcx, 8)
    mov %r9, 8(%rsi, %rcx, 8)
    mov %r10, 16(%rsi, %rcx, 8)
    mov %r11, 24(%rsi, %rcx, 8)
    mov %r12, 32(%rsi, %rcx, 8)
    mov %r13, 40(%rsi, %rcx, 8)
    mov %r14, 48(%rsi, %rcx, 8)
    mov %r15, 56(%rsi, %rcx, 8)

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx

    add $8, %rcx
    jmp .Louter_loop

.Ldone:
    ret
    .size sort8, .-sort8
