.globl sort8
.type sort8, @function

sort8:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Compute number of groups = n / 8
    movq %rdi, %rax
    shrq $3, %rax          # rax = n / 8
    movq %rax, %rbx        # rbx = group count

    # No groups? (should not happen) -> return
    testq %rbx, %rbx
    jz .Ldone

    # r9 = group index (g)
    xorl %r9d, %r9d

.Lloop:
    # r8 = a + g*64
    imulq $64, %r9, %r10
    movq %rsi, %r8
    addq %r10, %r8

    # Load 8 long values into r12-r15, rax, rcx, rdx, r11
    movq 0(%r8), %r12
    movq 8(%r8), %r13
    movq 16(%r8), %r14
    movq 24(%r8), %r15
    movq 32(%r8), %rax
    movq 40(%r8), %rcx
    movq 48(%r8), %rdx
    movq 56(%r8), %r11

    # ---------- Sorting network for 8 elements ----------
    # Compare-exchange (0,1)
    cmpq %r13, %r12
    jle .Lskip01
    xchgq %r12, %r13
.Lskip01:
    # (2,3)
    cmpq %r15, %r14
    jle .Lskip23
    xchgq %r14, %r15
.Lskip23:
    # (4,5)
    cmpq %rcx, %rax
    jle .Lskip45
    xchgq %rax, %rcx
.Lskip45:
    # (6,7)
    cmpq %r11, %rdx
    jle .Lskip67
    xchgq %rdx, %r11
.Lskip67:

    # (0,2)
    cmpq %r14, %r12
    jle .Lskip02
    xchgq %r12, %r14
.Lskip02:
    # (1,3)
    cmpq %r15, %r13
    jle .Lskip13
    xchgq %r13, %r15
.Lskip13:
    # (4,6)
    cmpq %rdx, %rax
    jle .Lskip46
    xchgq %rax, %rdx
.Lskip46:
    # (5,7)
    cmpq %r11, %rcx
    jle .Lskip57
    xchgq %rcx, %r11
.Lskip57:

    # (0,4)
    cmpq %rax, %r12
    jle .Lskip04
    xchgq %r12, %rax
.Lskip04:
    # (1,5)
    cmpq %rcx, %r13
    jle .Lskip15
    xchgq %r13, %rcx
.Lskip15:
    # (2,6)
    cmpq %rdx, %r14
    jle .Lskip26
    xchgq %r14, %rdx
.Lskip26:
    # (3,7)
    cmpq %r11, %r15
    jle .Lskip37
    xchgq %r15, %r11
.Lskip37:

    # (1,2)
    cmpq %r14, %r13
    jle .Lskip12
    xchgq %r13, %r14
.Lskip12:
    # (5,6)
    cmpq %rdx, %rcx
    jle .Lskip56
    xchgq %rcx, %rdx
.Lskip56:

    # (0,1)
    cmpq %r13, %r12
    jle .Lskip01b
    xchgq %r12, %r13
.Lskip01b:
    # (2,3)
    cmpq %r15, %r14
    jle .Lskip23b
    xchgq %r14, %r15
.Lskip23b:
    # (4,5)
    cmpq %rcx, %rax
    jle .Lskip45b
    xchgq %rax, %rcx
.Lskip45b:
    # (6,7)
    cmpq %r11, %rdx
    jle .Lskip67b
    xchgq %rdx, %r11
.Lskip67b:

    # (2,4)
    cmpq %rax, %r14
    jle .Lskip24
    xchgq %r14, %rax
.Lskip24:
    # (3,5)
    cmpq %rcx, %r15
    jle .Lskip35
    xchgq %r15, %rcx
.Lskip35:

    # (1,4)
    cmpq %rax, %r13
    jle .Lskip14
    xchgq %r13, %rax
.Lskip14:
    # (3,4)
    cmpq %rax, %r15
    jle .Lskip34
    xchgq %r15, %rax
.Lskip34:

    # Store back
    movq %r12, 0(%r8)
    movq %r13, 8(%r8)
    movq %r14, 16(%r8)
    movq %r15, 24(%r8)
    movq %rax, 32(%r8)
    movq %rcx, 40(%r8)
    movq %rdx, 48(%r8)
    movq %r11, 56(%r8)

    # Next group
    incq %r9
    cmpq %rbx, %r9
    jl .Lloop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size sort8, .-sort8
