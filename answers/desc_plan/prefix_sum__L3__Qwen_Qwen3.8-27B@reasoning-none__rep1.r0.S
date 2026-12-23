	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# Arguments:
	# %rdi = n
	# %rsi = a
	# %rdx = out

	movq %rsi, %r8      # r8 = source pointer
	movq %rdx, %r9      # r9 = destination pointer
	movq %rdi, %rcx     # rcx = n (loop counter)
	movq $0, %r10       # r10 = running sum = 0

	jmp .Lloop_check

.Lloop:
	movq (%r8), %rax    # load a[i]
	addq %rax, %r10     # running sum += a[i]
	movq %r10, (%r9)    # out[i] = running sum
	addq $8, %r8        # next source
	addq $8, %r9        # next destination
	decq %rcx           # decrement counter

.Lloop_check:
	jnz .Lloop
	ret
	.size prefix_sum, .-prefix_sum
