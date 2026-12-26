	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
    # System V calling convention:
    # %rdi = n
    # %rsi = a
    # %rdx = out

    # Save callee-saved registers we use
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rbp, %rsp

    # %rdi = n
    # %rsi = a
    # %rdx = out

    # Set up pointers
    movq %rsi, %r12      # r12 = a pointer
    movq %rdx, %r13      # r13 = out pointer
    movq %rdi, %r14      # r14 = n (count)

    # If n == 0, just return
    testq %r14, %r14
    jz .Ldone

    # Simple scalar loop
    # For each element i, out[i] = running_sum + a[i]
    # where running_sum starts at 0 and accumulates

    movq $0, %r15         # r15 = current prefix sum (running total)

.Lmain_loop:
    # Load a[i], add to running sum, store
    movq (%r12), %rax        # a[i]
    addq %r15, %rax          # rax = r15 + a[i]
    movq %rax, (%r13)        # out[i] = rax
    movq %rax, %r15          # update running sum

    # Advance pointers and decrement count
    addq $8, %r12
    addq $8, %r13
    decq %r14
    testq %r14, %r14
    jnz .Lmain_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

	.size prefix_sum, .-prefix_sum
