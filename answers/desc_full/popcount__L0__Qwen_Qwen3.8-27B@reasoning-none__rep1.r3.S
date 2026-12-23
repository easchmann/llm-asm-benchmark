	.text
	.globl popcount
	.type popcount, @function

popcount:
    # void popcount(long n, const unsigned long *a, long *counts)
    # rdi = n
    # rsi = a
    # rdx = counts

    testq %rdi, %rdi
    jle .Ldone

    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13

    movq %rsi, %r8        # r8 = a pointer
    movq %rdx, %r9        # r9 = counts pointer
    xorq %r10, %r10       # r10 = i (loop index)

.Lloop:
    movq %r10, %r11
    salq $3, %r11
    addq %r8, %r11        # r11 = &a[i]
    movq (%r11), %rax     # rax = a[i] = v
    xorq %r12, %r12       # r12 = c = 0
    testq %rax, %rax
    je .Lstore

.Lpopcnt_loop:
    movq %rax, %rbx
    decq %rbx
    andq %rbx, %rax
    incq %r12
    testq %rax, %rax
    jne .Lpopcnt_loop

.Lstore:
    movq %r10, %r13
    salq $3, %r13
    addq %r9, %r13        # r13 = &counts[i]
    movq %r12, (%r13)     # counts[i] = c
    incq %r10
    cmpq %rdi, %r10
    jl .Lloop

    # Restore callee-saved registers
    popq %r13
    popq %r12
    popq %rbx

.Ldone:
    ret

	.size popcount, .-popcount
