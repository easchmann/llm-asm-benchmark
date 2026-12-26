	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# Arguments (System V AMD64 ABI):
	# %rdi = n
	# %rsi = a (const long*)
	# %rdx = out (long*)

	movq %rsi, %r8          # r8 = current source pointer
	movq %rdx, %r9          # r9 = current destination pointer
	movq %rdi, %rcx         # rcx = number of elements to process
	xorq %r10, %r10         # r10 = running sum, initialize to 0

.Lprefix_sum_loop:
	movq (%r8), %rax        # load a[i]
	addq %rax, %r10         # running_sum += a[i]
	movq %r10, (%r9)        # out[i] = running_sum
	addq $8, %r8            # r8 += sizeof(long)
	addq $8, %r9            # r9 += sizeof(long)
	decq %rcx               # rcx--
	jnz .Lprefix_sum_loop   # if rcx != 0, loop

	ret
	.size prefix_sum, .-prefix_sum
