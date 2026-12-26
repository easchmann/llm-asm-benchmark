    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Number of blocks = n / 8
    movq %rdi, %r8
    shrq $3, %r8
    xorl %r9d, %r9d

.Lblock_loop:
    cmpq %r8, %r9
    jge .Ldone

    # r10 = a + r9*64  (each block is 8 longs of 8 bytes)
    movq %r9, %r10
    shlq $6, %r10
    addq %rsi, %r10

    # Load 8 longs into registers
    movq 0(%r10), %rax
    movq 8(%r10), %rbx
    movq 16(%r10), %rcx
    movq 24(%r10), %rdx
    movq 32(%r10), %r11
    movq 40(%r10), %r12
    movq 48(%r10), %r13
    movq 56(%r10), %r14

    # Compare-and-swap sequence (NET)
    # (0,1)
    cmpq %rbx, %rax
    jle .Lskip01
    xchgq %rax, %rbx
.Lskip01:
    # (2,3)
    cmpq %rdx, %rcx
    jle .Lskip23
    xchgq %rcx, %rdx
.Lskip23:
    # (4,5)
    cmpq %r12, %r11
    jle .Lskip45
    xchgq %r11, %r12
.Lskip45:
    # (6,7)
    cmpq %r14, %r13
    jle .Lskip67
    xchgq %r13, %r14
.Lskip67:
    # (0,2)
    cmpq %rcx, %rax
    jle .Lskip02
    xchgq %rax, %rcx
.Lskip02:
    # (1,3)
    cmpq %rdx, %rbx
    jle .Lskip13
    xchgq %rbx, %rdx
.Lskip13:
    # (4,6)
    cmpq %r13, %r11
    jle .Lskip46
    xchgq %r11, %r13
.Lskip46:
    # (5,7)
    cmpq %r14, %r12
    jle .Lskip57
    xchgq %r12, %r14
.Lskip57:
    # (1,2)
    cmpq %rcx, %rbx
    jle .Lskip12
    xchgq %rbx, %rcx
.Lskip12:
    # (5,6)
    cmpq %r13, %r12
    jle .Lskip56
    xchgq %r12, %r13
.Lskip56:
    # (0,4)
    cmpq %r11, %rax
    jle .Lskip04
    xchgq %rax, %r11
.Lskip04:
    # (3,7)
    cmpq %r14, %rdx
    jle .Lskip37
    xchgq %rdx, %r14
.Lskip37:
    # (1,5)
    cmpq %r12, %rbx
    jle .Lskip15
    xchgq %rbx, %r12
.Lskip15:
    # (2,6)
    cmpq %r13, %rcx
    jle .Lskip26
    xchgq %rcx, %r13
.Lskip26:
    # (1,4)
    cmpq %r11, %rbx
    jle .Lskip14
    xchgq %rbx, %r11
.Lskip14:
    # (3,6)
    cmpq %r13, %rdx
    jle .Lskip36
    xchgq %rdx, %r13
.Lskip36:
    # (2,4)
    cmpq %r11, %rcx
    jle .Lskip24
    xchgq %rcx, %r11
.Lskip24:
    # (3,5)
    cmpq %r12, %rdx
    jle .Lskip35
    xchgq %rdx, %r12
.Lskip35:
    # (3,4)
    cmpq %r11, %rdx
    jle .Lskip34
    xchgq %rdx, %r11
.Lskip34:

    # Store sorted values back
    movq %rax, 0(%r10)
    movq %rbx, 8(%r10)
    movq %rcx, 16(%r10)
    movq %rdx, 24(%r10)
    movq %r11, 32(%r10)
    movq %r12, 40(%r10)
    movq %r13, 48(%r10)
    movq %r14, 56(%r10)

    incq %r9
    jmp .Lblock_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size sort8, .-sort8
