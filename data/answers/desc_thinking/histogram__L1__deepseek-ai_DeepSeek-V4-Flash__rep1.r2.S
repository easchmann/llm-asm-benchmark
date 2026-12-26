	.text
	.globl histogram
	.type histogram, @function

histogram:
	# Arguments:
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist

	# Step 1: Zero the hist array
	movq $0, %rax          # zero the full 64-bit register
	movq %rdx, %r8         # r8 = nbins
zero_loop:
	movq $0, (%rcx,%rax,8)
	incq %rax
	cmpq %r8, %rax
	jl zero_loop

	# Step 2: Process data
	movq %rsi, %r9         # r9 = data pointer
	movq %rdi, %r10        # r10 = n
	xorq %r11, %r11        # r11 = index

	# Main loop, process one at a time (simple, correct)
main_loop:
	cmpq %r10, %r11
	jge done
	movq (%r9,%r11,8), %r12   # load data[i]
	addq $1, (%rcx,%r12,8)    # hist[data[i]]++
	incq %r11
	jmp main_loop

done:
	ret

	.size histogram, .-histogram
