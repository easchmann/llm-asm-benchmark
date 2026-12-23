    .text
    .globl sort8

.macro SWAP_IF_GT a, b
    mov %\a, %r10
    mov %\b, %r11
    cmp %\a, %\b
    cmovg %r11, %\a
    cmovg %r10, %\b
.endm

sort8:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = n, rsi = a
    mov %rdi, %rax                # rax = n
    shl $3, %rax                  # rax *= 8
    add %rsi, %rax                # rax = a + n*8 (end pointer)
    mov %rax, %r12                # r12 = end
    mov %rsi, %r13                # r13 = current pointer

.Lloop:
    cmp %r12, %r13
    jge .Ldone

    # Load 8 elements (indices 0..7)
    mov (%r13), %rax              # 0
    mov 8(%r13), %rbx             # 1
    mov 16(%r13), %rcx            # 2
    mov 24(%r13), %rdx            # 3
    mov 32(%r13), %rsi            # 4
    mov 40(%r13), %rdi            # 5
    mov 48(%r13), %r8             # 6
    mov 56(%r13), %r9             # 7

    # Sorting network (19 compare-swaps)
    SWAP_IF_GT rax, rbx           # (0,1)
    SWAP_IF_GT rcx, rdx           # (2,3)
    SWAP_IF_GT rsi, rdi           # (4,5)
    SWAP_IF_GT r8, r9             # (6,7)
    SWAP_IF_GT rax, rcx           # (0,2)
    SWAP_IF_GT rbx, rdx           # (1,3)
    SWAP_IF_GT rsi, r8            # (4,6)
    SWAP_IF_GT rdi, r9            # (5,7)
    SWAP_IF_GT rbx, rcx           # (1,2)
    SWAP_IF_GT rdi, r8            # (5,6)
    SWAP_IF_GT rax, rsi           # (0,4)
    SWAP_IF_GT rbx, rdi           # (1,5)
    SWAP_IF_GT rcx, r8            # (2,6)
    SWAP_IF_GT rdx, r9            # (3,7)
    SWAP_IF_GT rcx, rsi           # (2,4)
    SWAP_IF_GT rdx, rdi           # (3,5)
    SWAP_IF_GT rbx, rcx           # (1,2)  repeated
    SWAP_IF_GT rdx, rsi           # (3,4)
    SWAP_IF_GT rdi, r8            # (5,6)  repeated

    # Store sorted group
    mov %rax, (%r13)
    mov %rbx, 8(%r13)
    mov %rcx, 16(%r13)
    mov %rdx, 24(%r13)
    mov %rsi, 32(%r13)
    mov %rdi, 40(%r13)
    mov %r8, 48(%r13)
    mov %r9, 56(%r13)

    add $64, %r13
    jmp .Lloop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
