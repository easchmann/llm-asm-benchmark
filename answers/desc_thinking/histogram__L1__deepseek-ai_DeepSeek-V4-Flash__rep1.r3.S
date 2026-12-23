	.text
	.globl histogram
	.type histogram, @function

histogram:
	# Preserve callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Arguments:
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist

	# Step 1: Zero the hist array (use r8 as index)
	movq $0, %r8
zero_loop:
	movq $0, (%rcx,%r8,8)
	incq %r8
	cmpq %rdx, %r8
	jl zero_loop

	# Step 2: Process data
	movq %rdi, %r9        # r9 = n
	movq %rsi, %r10       # r10 = data pointer
	movq %rcx, %r11       # r11 = hist pointer
	xorq %r12, %r12       # r12 = index

main_loop:
	cmpq %r9, %r12
	jge done
	movq (%r10,%r12,8), %r13   # load data[i]
	movq (%r11,%r13,8), %r14   # load hist[data[i]]
	incq %r14
	movq %r14, (%r11,%r13,8)   # and store back
	incq %r12
	jmp main_loop

done:
	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size histogram, .-histogram
