    .text
    .globl sort8
    .type sort8, @function

.macro CE a, b
    mov     \a, %rdi
    cmp     \b, \a
    cmovg   \b, \a
    cmovg   %rdi, \b
.endm

sort8:
    test    %rdi, %rdi
    jle     .Ldone
    push    %rbx
    push    %r12
    lea     (%rsi,%rdi,8), %r12
.Lloop:
    mov     0(%rsi), %r8
    mov     8(%rsi), %r9
    mov     16(%rsi), %r10
    mov     24(%rsi), %r11
    mov     32(%rsi), %rdx
    mov     40(%rsi), %rcx
    mov     48(%rsi), %rax
    mov     56(%rsi), %rbx

    CE %r8,  %r9
    CE %r10, %r11
    CE %rdx, %rcx
    CE %rax, %rbx
    CE %r8,  %r10
    CE %r9,  %r11
    CE %rdx, %rax
    CE %rcx, %rbx
    CE %r9,  %r10
    CE %rcx, %rax
    CE %r8,  %rdx
    CE %r11, %rbx
    CE %r9,  %rcx
    CE %r10, %rax
    CE %r9,  %rdx
    CE %r11, %rax
    CE %r10, %rdx
    CE %r11, %rcx
    CE %r11, %rdx

    mov     %r8,  0(%rsi)
    mov     %r9,  8(%rsi)
    mov     %r10, 16(%rsi)
    mov     %r11, 24(%rsi)
    mov     %rdx, 32(%rsi)
    mov     %rcx, 40(%rsi)
    mov     %rax, 48(%rsi)
    mov     %rbx, 56(%rsi)

    add     $64, %rsi
    cmp     %r12, %rsi
    jb      .Lloop
    pop     %r12
    pop     %rbx
.Ldone:
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
