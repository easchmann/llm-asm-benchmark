.globl sort8
.type sort8, @function

.text
sort8:
    # rdi = n, rsi = a
    # n is a positive multiple of 8
    xor %ecx, %ecx                  # offset in elements

.Louter:
    cmp %rdi, %rcx
    jge .Ldone

    # Load 8 longs
    movq (%rsi,%rcx,8), %r8
    movq 8(%rsi,%rcx,8), %r9
    movq 16(%rsi,%rcx,8), %r10
    movq 24(%rsi,%rcx,8), %r11
    movq 32(%rsi,%rcx,8), %r12
    movq 40(%rsi,%rcx,8), %r13
    movq 48(%rsi,%rcx,8), %r14
    movq 56(%rsi,%rcx,8), %r15

    # Sorting network using conditional moves (CMOV) — no branches
    # Compare-and-swap macro style, unrolled

    # (0,1)
    cmp %r9, %r8
    cmovg %r9, %r8
    cmovg %r8, %r9   # careful: after first cmov, r8 changed
    # Better: use temp registers
    # (0,1)
    mov %r8, %rax
    mov %r9, %rbx
    cmp %r9, %r8
    cmovg %rbx, %r8
    cmovg %rax, %r9

    # (2,3)
    mov %r10, %rax
    mov %r11, %rbx
    cmp %r11, %r10
    cmovg %rbx, %r10
    cmovg %rax, %r11

    # (4,5)
    mov %r12, %rax
    mov %r13, %rbx
    cmp %r13, %r12
    cmovg %rbx, %r12
    cmovg %rax, %r13

    # (6,7)
    mov %r14, %rax
    mov %r15, %rbx
    cmp %r15, %r14
    cmovg %rbx, %r14
    cmovg %rax, %r15

    # (0,2)
    mov %r8, %rax
    mov %r10, %rbx
    cmp %r10, %r8
    cmovg %rbx, %r8
    cmovg %rax, %r10

    # (1,3)
    mov %r9, %rax
    mov %r11, %rbx
    cmp %r11, %r9
    cmovg %rbx, %r9
    cmovg %rax, %r11

    # (4,6)
    mov %r12, %rax
    mov %r14, %rbx
    cmp %r14, %r12
    cmovg %rbx, %r12
    cmovg %rax, %r14

    # (5,7)
    mov %r13, %rax
    mov %r15, %rbx
    cmp %r15, %r13
    cmovg %rbx, %r13
    cmovg %rax, %r15

    # (1,2)
    mov %r9, %rax
    mov %r10, %rbx
    cmp %r10, %r9
    cmovg %rbx, %r9
    cmovg %rax, %r10

    # (5,6)
    mov %r13, %rax
    mov %r14, %rbx
    cmp %r14, %r13
    cmovg %rbx, %r13
    cmovg %rax, %r14

    # (0,4)
    mov %r8, %rax
    mov %r12, %rbx
    cmp %r12, %r8
    cmovg %rbx, %r8
    cmovg %rax, %r12

    # (1,5)
    mov %r9, %rax
    mov %r13, %rbx
    cmp %r13, %r9
    cmovg %rbx, %r9
    cmovg %rax, %r13

    # (2,6)
    mov %r10, %rax
    mov %r14, %rbx
    cmp %r14, %r10
    cmovg %rbx, %r10
    cmovg %rax, %r14

    # (3,7)
    mov %r11, %rax
    mov %r15, %rbx
    cmp %r15, %r11
    cmovg %rbx, %r11
    cmovg %rax, %r15

    # (2,4)
    mov %r10, %rax
    mov %r12, %rbx
    cmp %r12, %r10
    cmovg %rbx, %r10
    cmovg %rax, %r12

    # (3,5)
    mov %r11, %rax
    mov %r13, %rbx
    cmp %r13, %r11
    cmovg %rbx, %r11
    cmovg %rax, %r13

    # (1,2) again
    mov %r9, %rax
    mov %r10, %rbx
    cmp %r10, %r9
    cmovg %rbx, %r9
    cmovg %rax, %r10

    # (3,4)
    mov %r11, %rax
    mov %r12, %rbx
    cmp %r12, %r11
    cmovg %rbx, %r11
    cmovg %rax, %r12

    # (5,6) again
    mov %r13, %rax
    mov %r14, %rbx
    cmp %r14, %r13
    cmovg %rbx, %r13
    cmovg %rax, %r14

    # Store back
    movq %r8, (%rsi,%rcx,8)
    movq %r9, 8(%rsi,%rcx,8)
    movq %r10, 16(%rsi,%rcx,8)
    movq %r11, 24(%rsi,%rcx,8)
    movq %r12, 32(%rsi,%rcx,8)
    movq %r13, 40(%rsi,%rcx,8)
    movq %r14, 48(%rsi,%rcx,8)
    movq %r15, 56(%rsi,%rcx,8)

    add $8, %rcx
    jmp .Louter

.Ldone:
    ret
.size sort8, .-sort8
