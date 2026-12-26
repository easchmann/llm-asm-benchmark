    .text
    .globl sort8
sort8:
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rcx
    shr $3, %rcx
    test %rcx, %rcx
    jz .Ldone

    .macro SORT2 lo, hi
        mov \lo, %rax
        cmp \hi, \lo
        cmovg \hi, \lo
        cmovg %rax, \hi
    .endm

.Lloop:
    mov 0(%rsi), %r8
    mov 8(%rsi), %r9
    mov 16(%rsi), %r10
    mov 24(%rsi), %r11
    mov 32(%rsi), %r12
    mov 40(%rsi), %r13
    mov 48(%rsi), %r14
    mov 56(%rsi), %r15

    /* bubble sort: 8 elements, ascending */
    SORT2 %r8, %r9
    SORT2 %r9, %r10
    SORT2 %r10, %r11
    SORT2 %r11, %r12
    SORT2 %r12, %r13
    SORT2 %r13, %r14
    SORT2 %r14, %r15

    SORT2 %r8, %r9
    SORT2 %r9, %r10
    SORT2 %r10, %r11
    SORT2 %r11, %r12
    SORT2 %r12, %r13
    SORT2 %r13, %r14

    SORT2 %r8, %r9
    SORT2 %r9, %r10
    SORT2 %r10, %r11
    SORT2 %r11, %r12
    SORT2 %r12, %r13

    SORT2 %r8, %r9
    SORT2 %r9, %r10
    SORT2 %r10, %r11
    SORT2 %r11, %r12

    SORT2 %r8, %r9
    SORT2 %r9, %r10
    SORT2 %r10, %r11

    SORT2 %r8, %r9
    SORT2 %r9, %r10

    SORT2 %r8, %r9

    mov %r8, 0(%rsi)
    mov %r9, 8(%rsi)
    mov %r10, 16(%rsi)
    mov %r11, 24(%rsi)
    mov %r12, 32(%rsi)
    mov %r13, 40(%rsi)
    mov %r14, 48(%rsi)
    mov %r15, 56(%rsi)

    add $64, %rsi
    dec %rcx
    jnz .Lloop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
