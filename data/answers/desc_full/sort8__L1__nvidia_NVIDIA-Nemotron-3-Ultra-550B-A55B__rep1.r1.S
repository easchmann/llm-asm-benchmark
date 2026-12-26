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
    shr $3, %r12            # n /= 8 (number of groups)
    test %r12, %r12
    jz 1f                   # if n == 0, skip

.loop:
    # Load 8 elements from memory into registers
    mov (%rsi), %rax        # a[0]
    mov 8(%rsi), %rcx       # a[1]
    mov 16(%rsi), %rdx      # a[2]
    mov 24(%rsi), %rdi      # a[3]
    mov 32(%rsi), %r8       # a[4]
    mov 40(%rsi), %r9       # a[5]
    mov 48(%rsi), %r10      # a[6]
    mov 56(%rsi), %r11      # a[7]

    # Batcher's bitonic sorting network for 8 elements (19 comparators, 7 stages)
    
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

    # Stage 3: (1,2), (5,6)
    CSWAP %rcx, %rdx, %r13
    CSWAP %r9,  %r10, %r13

    # Stage 4: (0,4), (1,5), (2,6), (3,7)
    CSWAP %rax, %r8,  %r13
    CSWAP %rcx, %r9,  %r13
    CSWAP %rdx, %r10, %r13
    CSWAP %rdi, %r11, %r13

    # Stage 5: (0,1), (2,3), (4,5), (6,7)
    CSWAP %rax, %rcx, %r13
    CSWAP %rdx, %rdi, %r13
    CSWAP %r8,  %r9,  %r13
    CSWAP %r10, %r11, %r13

    # Stage 6: (1,2), (3,4), (5,6)
    CSWAP %rcx, %rdx, %r13
    CSWAP %rdi, %r8,  %r13
    CSWAP %r9,  %r10, %r13

    # Stage 7: (0,1), (2,3), (4,5), (6,7)
    CSWAP %rax, %rcx, %r13
    CSWAP %rdx, %rdi, %r13
    CSWAP %r8,  %r9,  %r13
    CSWAP %r10, %r11, %r13

    # Store sorted elements back to memory
    mov %rax, (%rsi)
    mov %rcx, 8(%rsi)
    mov %rdx, 16(%rsi)
    mov %rdi, 24(%rsi)
    mov %r8,  32(%rsi)
    mov %r9,  40(%rsi)
    mov %r10, 48(%rsi)
    mov %r11, 56(%rsi)

    add $64, %rsi           # advance to next group of 8 (8 * 8 bytes)
    dec %r12
    jnz .loop

1:
    pop %r13
    pop %r12
    ret

.size sort8, .-sort8
