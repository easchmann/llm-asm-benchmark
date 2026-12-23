    .code64
    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor r12, r12              # carry = 0

.Lmain:
    cmp rdi, 8
    jb  .Ltail

    mov  r8,  [rsi]
    mov  r9,  [rsi+8]
    mov  r10, [rsi+16]
    mov  r11, [rsi+24]
    mov  r13, [rsi+32]
    mov  r14, [rsi+40]
    mov  r15, [rsi+48]
    mov  rbx, [rsi+56]

    # Intra-block prefix sums
    add  r9,  r8
    add  r10, r9
    add  r11, r10
    add  r13, r11
    add  r14, r13
    add  r15, r14
    add  rbx, r15

    # Add carry from previous block
    add  r8,  r12
    add  r9,  r12
    add  r10, r12
    add  r11, r12
    add  r13, r12
    add  r14, r12
    add  r15, r12
    add  rbx, r12

    # Store results
    mov  [rdx],    r8
    mov  [rdx+8],  r9
    mov  [rdx+16], r10
    mov  [rdx+24], r11
    mov  [rdx+32], r13
    mov  [rdx+40], r14
    mov  [rdx+48], r15
    mov  [rdx+56], rbx

    # Update carry
    mov  r12, rbx

    add  rsi, 64
    add  rdx, 64
    sub  rdi, 8
    jmp  .Lmain

.Ltail:
    test rdi, rdi
    je   .Ldone

.Ltail_loop:
    mov  r8, [rsi]
    add  r12, r8
    mov  [rdx], r12
    add  rsi, 8
    add  rdx, 8
    dec  rdi
    jnz  .Ltail_loop

.Ldone:
    ret

    .size prefix_sum, . - prefix_sum
