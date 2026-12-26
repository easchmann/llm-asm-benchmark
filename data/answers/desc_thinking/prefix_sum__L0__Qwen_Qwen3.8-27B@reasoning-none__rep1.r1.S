	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
    # Arguments:
    #   %rdi = n
    #   %rsi = a
    #   %rdx = out

    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r14

    # Check if n <= 0
    testq %rdi, %rdi
    jle .Lend

    # Setup
    # %rbx = a
    # %r12 = out
    # %rdi = n
    # %r14 = running sum s
    # %rcx = index i

    movq %rsi, %rbx   # a
    movq %rdx, %r12   # out

    xorq %rcx, %rcx   # i = 0
    xorq %r14, %r14   # s = 0

.Lloop:
    # Load a[i]
    movq (%rbx,%rcx,8), %rax

    # s += a[i]
    addq %rax, %r14

    # out[i] = s
    movq %r14, (%r12,%rcx,8)

    # i++
    incq %rcx

    # Check i < n
    cmpq %rdi, %rcx
    jl .Lloop

.Lend:
    # Restore callee-saved registers
    popq %r14
    popq %r12
    popq %rbx
    ret

	.size prefix_sum, .-prefix_sum
