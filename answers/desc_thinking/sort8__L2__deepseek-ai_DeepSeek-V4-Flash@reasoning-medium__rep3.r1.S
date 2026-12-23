.section .text
.globl sort8
.type sort8, @function

.macro SWAP_IF_GREATER r1, r2, n
    cmpq \r2, \r1
    jle .Lskip\n
    xchgq \r1, \r2
.Lskip\n:
.endm

sort8:
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rdi, %rax          # rax = a
    mov %rsi, %rcx          # rcx = n
    shr $3, %rcx            # rcx = n/8
    test %rcx, %rcx
    jz .Lend

.Lblock_loop:
    # Load 8 longs
    mov 0(%rax), %r8
    mov 8(%rax), %r9
    mov 16(%rax), %r10
    mov 24(%rax), %r11
    mov 32(%rax), %r12
    mov 40(%rax), %r13
    mov 48(%rax), %r14
    mov 56(%rax), %r15

    # Sorting network (all pairs, guaranteed to sort)
    SWAP_IF_GREATER r8, r9, 1
    SWAP_IF_GREATER r8, r10, 2
    SWAP_IF_GREATER r8, r11, 3
    SWAP_IF_GREATER r8, r12, 4
    SWAP_IF_GREATER r8, r13, 5
    SWAP_IF_GREATER r8, r14, 6
    SWAP_IF_GREATER r8, r15, 7

    SWAP_IF_GREATER r9, r10, 8
    SWAP_IF_GREATER r9, r11, 9
    SWAP_IF_GREATER r9, r12, 10
    SWAP_IF_GREATER r9, r13, 11
    SWAP_IF_GREATER r9, r14, 12
    SWAP_IF_GREATER r9, r15, 13

    SWAP_IF_GREATER r10, r11, 14
    SWAP_IF_GREATER r10, r12, 15
    SWAP_IF_GREATER r10, r13, 16
    SWAP_IF_GREATER r10, r14, 17
    SWAP_IF_GREATER r10, r15, 18

    SWAP_IF_GREATER r11, r12, 19
    SWAP_IF_GREATER r11, r13, 20
    SWAP_IF_GREATER r11, r14, 21
    SWAP_IF_GREATER r11, r15, 22

    SWAP_IF_GREATER r12, r13, 23
    SWAP_IF_GREATER r12, r14, 24
    SWAP_IF_GREATER r12, r15, 25

    SWAP_IF_GREATER r13, r14, 26
    SWAP_IF_GREATER r13, r15, 27

    SWAP_IF_GREATER r14, r15, 28

    # Store back
    mov %r8, 0(%rax)
    mov %r9, 8(%rax)
    mov %r10, 16(%rax)
    mov %r11, 24(%rax)
    mov %r12, 32(%rax)
    mov %r13, 40(%rax)
    mov %r14, 48(%rax)
    mov %r15, 56(%rax)

    add $64, %rax
    dec %rcx
    jnz .Lblock_loop

.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
.size sort8, .-sort8
