    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14

    mov     r12, rdi
    mov     r13, rsi
    mov     r14, rdx
    xor     rbx, rbx

.Lloop:
    test    r12, r12
    je      .Ldone
    mov     rax, [r13]
    add     rbx, rax
    mov     [r14], rbx
    add     r13, 8
    add     r14, 8
    dec     r12
    jmp     .Lloop

.Ldone:
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret
