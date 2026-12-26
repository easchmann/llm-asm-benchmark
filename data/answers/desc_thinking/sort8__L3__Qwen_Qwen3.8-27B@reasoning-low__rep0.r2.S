.code64
.globl sort8
.type sort8, @function

sort8:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov rcx, rdi
    shr rcx, 3
    jz .Ldone

.Lloop:
    mov r8,  [rsi]
    mov r9,  [rsi+8]
    mov r10, [rsi+16]
    mov r11, [rsi+24]
    mov r12, [rsi+32]
    mov r13, [rsi+40]
    mov r14, [rsi+48]
    mov r15, [rsi+56]

    # Stage 1: (0,1) (2,3) (4,5) (6,7) ascending
    cmp r8, r9
    mov rbx, r8
    cmovg r8, r9
    cmovg r9, rbx

    cmp r10, r11
    mov rbx, r10
    cmovg r10, r11
    cmovg r11, rbx

    cmp r12, r13
    mov rbx, r12
    cmovg r12, r13
    cmovg r13, rbx

    cmp r14, r15
    mov rbx, r14
    cmovg r14, r15
    cmovg r15, rbx

    # Stage 2: (0,2) asc, (1,3) asc, (4,6) desc, (5,7) desc
    cmp r8, r10
    mov rbx, r8
    cmovg r8, r10
    cmovg r10, rbx

    cmp r9, r11
    mov rbx, r9
    cmovg r9, r11
    cmovg r11, rbx

    cmp r12, r14
    mov rbx, r12
    cmovl r12, r14
    cmovl r14, rbx

    cmp r13, r15
    mov rbx, r13
    cmovl r13, r15
    cmovl r15, rbx

    # Stage 3: (0,4) (1,5) (2,6) (3,7) ascending
    cmp r8, r12
    mov rbx, r8
    cmovg r8, r12
    cmovg r12, rbx

    cmp r9, r13
    mov rbx, r9
    cmovg r9, r13
    cmovg r13, rbx

    cmp r10, r14
    mov rbx, r10
    cmovg r10, r14
    cmovg r14, rbx

    cmp r11, r15
    mov rbx, r11
    cmovg r11, r15
    cmovg r15, rbx

    # Stage 4: (0,2) (1,3) (4,6) (5,7) ascending
    cmp r8, r10
    mov rbx, r8
    cmovg r8, r10
    cmovg r10, rbx

    cmp r9, r11
    mov rbx, r9
    cmovg r9, r11
    cmovg r11, rbx

    cmp r12, r14
    mov rbx, r12
    cmovg r12, r14
    cmovg r14, rbx

    cmp r13, r15
    mov rbx, r13
    cmovg r13, r15
    cmovg r15, rbx

    # Stage 5: (0,1) (2,3) (4,5) (6,7) ascending
    cmp r8, r9
    mov rbx, r8
    cmovg r8, r9
    cmovg r9, rbx

    cmp r10, r11
    mov rbx, r10
    cmovg r10, r11
    cmovg r11, rbx

    cmp r12, r13
    mov rbx, r12
    cmovg r12, r13
    cmovg r13, rbx

    cmp r14, r15
    mov rbx, r14
    cmovg r14, r15
    cmovg r15, rbx

    mov [rsi],    r8
    mov [rsi+8],  r9
    mov [rsi+16], r10
    mov [rsi+24], r11
    mov [rsi+32], r12
    mov [rsi+40], r13
    mov [rsi+48], r14
    mov [rsi+56], r15

    add rsi, 64
    dec rcx
    jnz .Lloop
.Ldone:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
