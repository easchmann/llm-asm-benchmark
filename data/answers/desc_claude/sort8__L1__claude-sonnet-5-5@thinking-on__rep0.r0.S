    .text
    .globl sort8
    .type sort8, @function

    .macro CE x, y
    mov     \x, %r12
    cmp     \y, %r12
    cmovg   \y, \x
    cmovg   %r12, \y
    .endm

sort8:
    push    %rbx
    push    %r12
    shr     $3, %rdi
    jz      2f
1:
    mov     0(%rsi), %r8
    mov     8(%rsi), %r9
    mov     16(%rsi), %r10
    mov     24(%rsi), %r11
    mov     32(%rsi), %rax
    mov     40(%rsi), %rcx
    mov     48(%rsi), %rdx
    mov     56(%rsi), %rbx

    CE %r8, %r10
    CE %r9, %r11
    CE %rax, %rdx
    CE %rcx, %rbx

    CE %r8, %rax
    CE %r9, %rcx
    CE %r10, %rdx
    CE %r11, %rbx

    CE %r8, %r9
    CE %r10, %r11
    CE %rax, %rcx
    CE %rdx, %rbx

    CE %r10, %rax
    CE %r11, %rcx

    CE %r9, %rax
    CE %r11, %rdx

    CE %r9, %r10
    CE %r11, %rax
    CE %rcx, %rdx

    mov     %r8, 0(%rsi)
    mov     %r9, 8(%rsi)
    mov     %r10, 16(%rsi)
    mov     %r11, 24(%rsi)
    mov     %rax, 32(%rsi)
    mov     %rcx, 40(%rsi)
    mov     %rdx, 48(%rsi)
    mov     %rbx, 56(%rsi)

    add     $64, %rsi
    dec     %rdi
    jnz     1b
2:
    pop     %r12
    pop     %rbx
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
