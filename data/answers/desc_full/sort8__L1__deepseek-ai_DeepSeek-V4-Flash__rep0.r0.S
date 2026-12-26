    .text
    .globl sort8

# void sort8(long n, long *a)
# rdi = n, rsi = a
# n is a positive multiple of 8.

sort8:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # r12 = a (base pointer)
    movq %rsi, %r12
    # r13 = number of groups = n / 8
    movq %rdi, %r13
    shrq $3, %r13

    # Iterate over each group
    xorl %r14d, %r14d          # group index g = 0
.Lloop_groups:
    cmpq %r13, %r14
    jae .Ldone

    # Load the 8 elements of the current group
    # r15 = pointer to group start = a + 8*g
    movq %r14, %r15
    shlq $3, %r15              # multiply by 8 (long size)
    addq %r12, %r15

    # Load all 8 longs into registers (we will use 4 pairs)
    movq 0(%r15), %rax
    movq 8(%r15), %rbx
    movq 16(%r15), %rcx
    movq 24(%r15), %rdx
    movq 32(%r15), %rsi
    movq 40(%r15), %rdi
    movq 48(%r15), %r8
    movq 56(%r15), %r9

    # Apply a sorting network for 8 elements.
    # This is a classical optimal comparison network (Batcher’s odd-even mergesort for 8).

    # --- Layer 1: compare-exchange (0,1), (2,3), (4,5), (6,7)
    cmpq %rbx, %rax
    jle .Lskip1a
    xchgq %rax, %rbx
.Lskip1a:
    cmpq %rdx, %rcx
    jle .Lskip1b
    xchgq %rcx, %rdx
.Lskip1b:
    cmpq %rdi, %rsi
    jle .Lskip1c
    xchgq %rsi, %rdi
.Lskip1c:
    cmpq %r9, %r8
    jle .Lskip1d
    xchgq %r8, %r9
.Lskip1d:

    # --- Layer 2: compare-exchange (0,2), (1,3), (4,6), (5,7)
    cmpq %rcx, %rax
    jle .Lskip2a
    xchgq %rax, %rcx
.Lskip2a:
    cmpq %rdx, %rbx
    jle .Lskip2b
    xchgq %rbx, %rdx
.Lskip2b:
    cmpq %r8, %rsi
    jle .Lskip2c
    xchgq %rsi, %r8
.Lskip2c:
    cmpq %r9, %rdi
    jle .Lskip2d
    xchgq %rdi, %r9
.Lskip2d:

    # --- Layer 3: compare-exchange (0,4), (1,5), (2,6), (3,7)
    cmpq %rsi, %rax
    jle .Lskip3a
    xchgq %rax, %rsi
.Lskip3a:
    cmpq %rdi, %rbx
    jle .Lskip3b
    xchgq %rbx, %rdi
.Lskip3b:
    cmpq %r8, %rcx
    jle .Lskip3c
    xchgq %rcx, %r8
.Lskip3c:
    cmpq %r9, %rdx
    jle .Lskip3d
    xchgq %rdx, %r9
.Lskip3d:

    # --- Layer 4: compare-exchange (1,2), (3,4), (5,6)
    cmpq %rcx, %rbx
    jle .Lskip4a
    xchgq %rbx, %rcx
.Lskip4a:
    cmpq %rsi, %rdx
    jle .Lskip4b
    xchgq %rdx, %rsi
.Lskip4b:
    cmpq %rdi, %r8
    jle .Lskip4c
    xchgq %r8, %rdi
.Lskip4c:

    # --- Layer 5: compare-exchange (1,4), (2,5), (3,6)
    cmpq %rsi, %rbx
    jle .Lskip5a
    xchgq %rbx, %rsi
.Lskip5a:
    cmpq %rdi, %rcx
    jle .Lskip5b
    xchgq %rcx, %rdi
.Lskip5b:
    cmpq %r8, %rdx
    jle .Lskip5c
    xchgq %rdx, %r8
.Lskip5c:

    # --- Layer 6: compare-exchange (2,4), (3,5)
    cmpq %rsi, %rcx
    jle .Lskip6a
    xchgq %rcx, %rsi
.Lskip6a:
    cmpq %rdi, %rdx
    jle .Lskip6b
    xchgq %rdx, %rdi
.Lskip6b:

    # --- Layer 7: compare-exchange (3,4)
    cmpq %rsi, %rdx
    jle .Lskip7
    xchgq %rdx, %rsi
.Lskip7:

    # Store the sorted values back
    movq %rax, 0(%r15)
    movq %rbx, 8(%r15)
    movq %rcx, 16(%r15)
    movq %rdx, 24(%r15)
    movq %rsi, 32(%r15)
    movq %rdi, 40(%r15)
    movq %r8, 48(%r15)
    movq %r9, 56(%r15)

    # Next group
    incq %r14
    jmp .Lloop_groups

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size sort8, .-sort8
