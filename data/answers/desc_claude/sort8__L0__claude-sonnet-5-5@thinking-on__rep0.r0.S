    .text
    .globl sort8
    .type sort8, @function

.macro CE x, y
    mov  \x, %rbx
    cmp  \y, \x
    cmovg \y, \x
    cmovg %rbx, \y
.endm

sort8:
    push %rbx
    push %r12
    test %rdi, %rdi
    jle  2f
    lea  (%rsi,%rdi,8), %rdi
1:
    mov  0(%rsi), %rax
    mov  8(%rsi), %rcx
    mov  16(%rsi), %rdx
    mov  24(%rsi), %r8
    mov  32(%rsi), %r9
    mov  40(%rsi), %r10
    mov  48(%rsi), %r11
    mov  56(%rsi), %r12

    CE %rax, %rcx
    CE %rdx, %r8
    CE %r9,  %r10
    CE %r11, %r12
    CE %rax, %rdx
    CE %rcx, %r8
    CE %r9,  %r11
    CE %r10, %r12
    CE %rcx, %rdx
    CE %r10, %r11
    CE %rax, %r9
    CE %r8,  %r12
    CE %rcx, %r10
    CE %rdx, %r11
    CE %rcx, %r9
    CE %r8,  %r11
    CE %rdx, %r9
    CE %r8,  %r10
    CE %r8,  %r9

    mov  %rax, 0(%rsi)
    mov  %rcx, 8(%rsi)
    mov  %rdx, 16(%rsi)
    mov  %r8,  24(%rsi)
    mov  %r9,  32(%rsi)
    mov  %r10, 40(%rsi)
    mov  %r11, 48(%rsi)
    mov  %r12, 56(%rsi)
    add  $64, %rsi
    cmp  %rdi, %rsi
    jb   1b
2:
    pop  %r12
    pop  %rbx
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
