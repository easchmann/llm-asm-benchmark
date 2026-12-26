.globl sort8
.type sort8, @function

# void sort8(long n, long *a)
#   n in %rdi (positive multiple of 8)
#   a in %rsi (array of long)
# Sorts each consecutive group of 8 elements in place.

sort8:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = n, rsi = a
    # group count = n / 8
    movq %rdi, %rax
    shrq $3, %rax              # number of groups

    xorl %ecx, %ecx            # group index = 0

.Lloop:
    cmpq %rax, %rcx
    jge .Ldone

    # byte offset = rcx * 64
    movq %rcx, %rdx
    shlq $6, %rdx              # rdx = offset

    # Load 8 longs from a + rdx into r8..r15
    # Using callee-saved regs (saved above)
    movq (%rsi,%rdx), %r8
    movq 8(%rsi,%rdx), %r9
    movq 16(%rsi,%rdx), %r10
    movq 24(%rsi,%rdx), %r11
    movq 32(%rsi,%rdx), %r12
    movq 40(%rsi,%rdx), %r13
    movq 48(%rsi,%rdx), %r14
    movq 56(%rsi,%rdx), %r15

    # Apply a standard 8-element sorting network (19 compare-exchange steps)
    # Each compare-exchange: if first > second, swap

    # (0,1)
    cmpq %r9, %r8
    jle .Lskip01
    xchgq %r8, %r9
.Lskip01:
    # (2,3)
    cmpq %r11, %r10
    jle .Lskip23
    xchgq %r10, %r11
.Lskip23:
    # (4,5)
    cmpq %r13, %r12
    jle .Lskip45
    xchgq %r12, %r13
.Lskip45:
    # (6,7)
    cmpq %r15, %r14
    jle .Lskip67
    xchgq %r14, %r15
.Lskip67:
    # (0,2)
    cmpq %r10, %r8
    jle .Lskip02
    xchgq %r8, %r10
.Lskip02:
    # (1,3)
    cmpq %r11, %r9
    jle .Lskip13
    xchgq %r9, %r11
.Lskip13:
    # (4,6)
    cmpq %r14, %r12
    jle .Lskip46
    xchgq %r12, %r14
.Lskip46:
    # (5,7)
    cmpq %r15, %r13
    jle .Lskip57
    xchgq %r13, %r15
.Lskip57:
    # (1,2)
    cmpq %r10, %r9
    jle .Lskip12
    xchgq %r9, %r10
.Lskip12:
    # (5,6)
    cmpq %r14, %r13
    jle .Lskip56
    xchgq %r13, %r14
.Lskip56:
    # (0,4)
    cmpq %r12, %r8
    jle .Lskip04
    xchgq %r8, %r12
.Lskip04:
    # (1,5)
    cmpq %r13, %r9
    jle .Lskip15
    xchgq %r9, %r13
.Lskip15:
    # (2,6)
    cmpq %r14, %r10
    jle .Lskip26
    xchgq %r10, %r14
.Lskip26:
    # (3,7)
    cmpq %r15, %r11
    jle .Lskip37
    xchgq %r11, %r15
.Lskip37:
    # (1,2)
    cmpq %r10, %r9
    jle .Lskip12b
    xchgq %r9, %r10
.Lskip12b:
    # (3,4)
    cmpq %r12, %r11
    jle .Lskip34
    xchgq %r11, %r12
.Lskip34:
    # (5,6)
    cmpq %r14, %r13
    jle .Lskip56b
    xchgq %r13, %r14
.Lskip56b:
    # (2,3)
    cmpq %r11, %r10
    jle .Lskip23b
    xchgq %r10, %r11
.Lskip23b:
    # (4,5)
    cmpq %r13, %r12
    jle .Lskip45b
    xchgq %r12, %r13
.Lskip45b:
    # (1,2)
    cmpq %r10, %r9
    jle .Lskip12c
    xchgq %r9, %r10
.Lskip12c:
    # (3,4)
    cmpq %r12, %r11
    jle .Lskip34b
    xchgq %r11, %r12
.Lskip34b:
    # (5,6)
    cmpq %r14, %r13
    jle .Lskip56c
    xchgq %r13, %r14
.Lskip56c:

    # Store back sorted values
    movq %r8, (%rsi,%rdx)
    movq %r9, 8(%rsi,%rdx)
    movq %r10, 16(%rsi,%rdx)
    movq %r11, 24(%rsi,%rdx)
    movq %r12, 32(%rsi,%rdx)
    movq %r13, 40(%rsi,%rdx)
    movq %r14, 48(%rsi,%rdx)
    movq %r15, 56(%rsi,%rdx)

    incq %rcx
    jmp .Lloop

.Ldone:
    # Restore callee-saved registers in reverse order
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size sort8, .-sort8
