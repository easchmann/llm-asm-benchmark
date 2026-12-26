    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    push   rbp
    mov    rbp, rsp
    push   rbx
    push   r12
    push   r13
    push   r14

    mov    r12, rdi        # r12 = n
    mov    r13, rsi        # r13 = a
    mov    r14, rdx        # r14 = out
    xor    rax, rax        # rax = running sum s = 0
    xor    rbx, rbx        # rbx = i = 0

.Lloop:
    lea    rcx, [rbx + 4]
    cmp    rcx, r12
    ja     .Ltail          # fewer than 4 elements remain

    mov    r8,  [r13 + rbx*8]
    mov    r9,  [r13 + rbx*8 + 8]
    mov    r10, [r13 + rbx*8 + 16]
    mov    r11, [r13 + rbx*8 + 24]

    add    rax, r8
    mov    [r14 + rbx*8], rax
    add    rax, r9
    mov    [r14 + rbx*8 + 8], rax
    add    rax, r10
    mov    [r14 + rbx*8 + 16], rax
    add    rax, r11
    mov    [r14 + rbx*8 + 24], rax

    add    rbx, $4
    jmp    .Lloop

.Ltail:
    cmp    rbx, r12
    je     .Ldone

    mov    r8, [r13 + rbx*8]
    add    rax, r8
    mov    [r14 + rbx*8], rax
    inc    rbx

    cmp    rbx, r12
    je     .Ldone

    mov    r8, [r13 + rbx*8]
    add    rax, r8
    mov    [r14 + rbx*8], rax
    inc    rbx

    cmp    rbx, r12
    je     .Ldone

    mov    r8, [r13 + rbx*8]
    add    rax, r8
    mov    [r14 + rbx*8], rax

.Ldone:
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    pop    rbp
    ret

    .size prefix_sum, . - prefix_sum
