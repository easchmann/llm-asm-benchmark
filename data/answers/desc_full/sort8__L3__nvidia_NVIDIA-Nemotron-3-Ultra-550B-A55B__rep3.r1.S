#define V0 r8
#define V1 r9
#define V2 r10
#define V3 r11
#define V4 r12
#define V5 r13
#define V6 r14
#define V7 r15

.macro CE low high
    mov %\low, %rax
    cmp %\high, %\low
    cmovg %\high, %\low
    cmovg %rax, %\high
.endm

.section .text
.globl sort8
.type sort8, @function
sort8:
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rcx        # n
    shr $3, %rcx          # rcx = n / 8
    test %rcx, %rcx
    jz .Lend

.Lloop:
    # Load 8 elements
    mov (%rsi), %V0
    mov 8(%rsi), %V1
    mov 16(%rsi), %V2
    mov 24(%rsi), %V3
    mov 32(%rsi), %V4
    mov 40(%rsi), %V5
    mov 48(%rsi), %V6
    mov 56(%rsi), %V7

    # Bubble sort (7 passes)
    CE V0, V1
    CE V1, V2
    CE V2, V3
    CE V3, V4
    CE V4, V5
    CE V5, V6
    CE V6, V7

    CE V0, V1
    CE V1, V2
    CE V2, V3
    CE V3, V4
    CE V4, V5
    CE V5, V6

    CE V0, V1
    CE V1, V2
    CE V2, V3
    CE V3, V4
    CE V4, V5

    CE V0, V1
    CE V1, V2
    CE V2, V3
    CE V3, V4

    CE V0, V1
    CE V1, V2
    CE V2, V3

    CE V0, V1
    CE V1, V2

    CE V0, V1

    # Store back
    mov %V0, (%rsi)
    mov %V1, 8(%rsi)
    mov %V2, 16(%rsi)
    mov %V3, 24(%rsi)
    mov %V4, 32(%rsi)
    mov %V5, 40(%rsi)
    mov %V6, 48(%rsi)
    mov %V7, 56(%rsi)

    add $64, %rsi
    dec %rcx
    jnz .Lloop

.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

.size sort8, .-sort8
