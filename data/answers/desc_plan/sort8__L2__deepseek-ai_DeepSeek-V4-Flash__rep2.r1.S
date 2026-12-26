.globl sort8
.type sort8, @function

.text

sort8:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # r14 = n / 8 (number of groups)
    movq %rdi, %r14
    shrq $3, %r14

    # r12 = a (pointer to current group)
    movq %rsi, %r12

    # r13 = 64 (bytes per group)
    movq $64, %r13

    # rbx = 0 (group counter)
    xorl %ebx, %ebx

.Lloop:
    cmpq %r14, %rbx
    jge .Ldone

    # Load 8 long values into registers for sorting
    movq 0(%r12), %rax
    movq 8(%r12), %rcx
    movq 16(%r12), %rdx
    movq 24(%r12), %rsi
    movq 32(%r12), %rdi
    movq 40(%r12), %r8
    movq 48(%r12), %r9
    movq 56(%r12), %r10

    # --- 8-element sorting network (19 comparators) ---
    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    cmpq %rcx, %rax
    jle .Lc01
    xchgq %rax, %rcx
.Lc01:
    cmpq %rsi, %rdx
    jle .Lc23
    xchgq %rdx, %rsi
.Lc23:
    cmpq %r8, %rdi
    jle .Lc45
    xchgq %rdi, %r8
.Lc45:
    cmpq %r10, %r9
    jle .Lc67
    xchgq %r9, %r10
.Lc67:

    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    cmpq %rdx, %rax
    jle .Lc02
    xchgq %rax, %rdx
.Lc02:
    cmpq %rsi, %rcx
    jle .Lc13
    xchgq %rcx, %rsi
.Lc13:
    cmpq %r9, %rdi
    jle .Lc46
    xchgq %rdi, %r9
.Lc46:
    cmpq %r10, %r8
    jle .Lc57
    xchgq %r8, %r10
.Lc57:

    # Stage 3: (0,4), (1,5), (2,6), (3,7)
    cmpq %rdi, %rax
    jle .Lc04
    xchgq %rax, %rdi
.Lc04:
    cmpq %r8, %rcx
    jle .Lc15
    xchgq %rcx, %r8
.Lc15:
    cmpq %r9, %rdx
    jle .Lc26
    xchgq %rdx, %r9
.Lc26:
    cmpq %r10, %rsi
    jle .Lc37
    xchgq %rsi, %r10
.Lc37:

    # Stage 4: (1,2), (3,4), (5,6)
    cmpq %rdx, %rcx
    jle .Lc12
    xchgq %rcx, %rdx
.Lc12:
    cmpq %rdi, %rsi
    jle .Lc34
    xchgq %rsi, %rdi
.Lc34:
    cmpq %r9, %r8
    jle .Lc56
    xchgq %r8, %r9
.Lc56:

    # Stage 5: (1,3), (2,5), (4,7)
    cmpq %rsi, %rcx
    jle .Lc13b
    xchgq %rcx, %rsi
.Lc13b:
    cmpq %r8, %rdx
    jle .Lc25
    xchgq %rdx, %r8
.Lc25:
    cmpq %r10, %rdi
    jle .Lc47
    xchgq %rdi, %r10
.Lc47:

    # Stage 6: (2,4), (3,5), (6,7)
    cmpq %rdi, %rdx
    jle .Lc24
    xchgq %rdx, %rdi
.Lc24:
    cmpq %r8, %rsi
    jle .Lc35
    xchgq %rsi, %r8
.Lc35:
    cmpq %r10, %r9
    jle .Lc67b
    xchgq %r9, %r10
.Lc67b:

    # Store sorted values back
    movq %rax, 0(%r12)
    movq %rcx, 8(%r12)
    movq %rdx, 16(%r12)
    movq %rsi, 24(%r12)
    movq %rdi, 32(%r12)
    movq %r8,  40(%r12)
    movq %r9,  48(%r12)
    movq %r10, 56(%r12)

    # Advance to next group
    incq %rbx
    addq %r13, %r12
    jmp .Lloop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size sort8, .-sort8

.section .note.GNU-stack,"",@progbits
