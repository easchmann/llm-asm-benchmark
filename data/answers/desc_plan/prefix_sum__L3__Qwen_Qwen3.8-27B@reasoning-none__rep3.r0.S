	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# Save callee-saved registers
	pushq %r15
	pushq %r14
	pushq %r13
	pushq %r12

	# Setup pointers
	# %rdi = n, %rsi = a, %rdx = out
	movq %rsi, %r12          # r12 = current ptr to a
	movq %rdx, %r13          # r13 = current ptr to out
	leaq (%rsi, %rdi, 8), %r14  # r14 = end ptr of a
	leaq (%rdx, %rdi, 8), %r15  # r15 = end ptr of out

	# Initialize running sum
	xorq %r11, %r11          # r11 = running sum = 0

loop_start:
	cmpq %r12, %r14          # compare current a ptr with end
	je loop_end

	movq (%r12), %rax        # load a[i]
	addq %rax, %r11          # sum += a[i]
	movq %r11, (%r13)        # out[i] = sum

	addq $8, %r12            # next a
	addq $8, %r13            # next out

	jmp loop_start

loop_end:
	# Restore callee-saved registers
	popq %r12
	popq %r13
	popq %r14
	popq %r15

	ret
	.size prefix_sum, .-prefix_sum
