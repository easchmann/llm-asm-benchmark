.section .text
.globl sort8
.type sort8, @function

.macro CSWAP a b tmp
    cmp \a, \b
    cmovg \a, \tmp
    cmovg \b, \a
    cmovg \tmp, \b
.endm

sort8:
    push %r12
    push %r13

    mov %rdi, %r12          # n (first argument)
    shr $3, %r12            # n /= 8
    test %r12, %r12
    jz 1f                   # if n == 0, skip

.loop:
    # Load 8 elements from memory into registers
    mov (%rsi), %rax
    mov 8(%rsi), %rcx
    mov 16(%rsi), %rdx
    mov 24(%rsi), %rdi
    mov 32(%rsi), %r8
    mov 40(%rsi), %r9
    mov 48(%rsi), %r10
    mov 56(%rsi), %r11

    # Bitonic sorting network for 8 elements
    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    CSWAP %rax, %rcx, %r13
    CSWAP %rdx, %rdi, %r13
    CSWAP %r8,  %r9,  %r13
    CSWAP %r10, %r11, %r13

    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    CSWAP %rax, %rdx, %r13
    CSWAP %rcx, %rdi, %r13
    CSWAP %r8,  %r10, %r13
    CSWAP %r9,  %r11, %r13

    # Stage 3: (0,4), (1,5), (2,6), (3,7)
    CSWAP %rax, %r8,  %r13
    CSWAP %rcx, %r9,  %r13
    CSWAP %rdx, %r10, %r13
    CSWAP %rdi, %r11, %r13

    # Stage 4: (0,1), (2,3), (4,5), (6,7)
    CSWAP %rax, %rcx, %r13
    CSWAP %rdx, %rdi, %r13
    CSWAP %r8,  %r9,  %r13
    CSWAP %r10, %r11, %r13

    # Stage 5: (1,2), (3,4), (5,6)
    CSWAP %rcx, %rdx, %r13
    CSWAP %rdi, %r8,  %r13
    CSWAP %r9,  %r10, %r13

    # Stage 6: (2,3), (4,5)
    CSWAP %rdx, %rdi, %r13
    CSWAP %r8,  %r9,  %r13

    # Stage 7: (3,4)
    CSWAP %rdi, %r8,  %r13

    # Store sorted elements back to memory
    mov %rax, (%rsi)
    mov %rcx, 8(%rsi)
    mov %rdx, 16(%rsi)
    mov %rdi, 24(%rsi)
    mov %r8,  32(%rsi)
    mov %r9,  40(%rsi)
    mov %r10, 48(%rsi)
    mov %r11, 56(%rsi)

    add $64, %rsi           # advance to next group of 8
    dec %r12
    jnz .loop

1:
    pop %r13
    pop %r12
    ret

.size sort8, .-sort8
