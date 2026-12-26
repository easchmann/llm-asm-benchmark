	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# rdi = n, rsi = a, rdx = out
	xorq %rax, %rax          # running sum = 0
	xorq %rcx, %rcx          # index = 0

.Lprefix_loop:
	movq (%rsi,%rcx,8), %r8  # load a[i]
	addq %r8, %rax            # sum += a[i]
	movq %rax, (%rdx,%rcx,8) # out[i] = sum
	incq %rcx                 # i++
	cmpq %rdi, %rcx
	jl .Lprefix_loop

	ret
	.size prefix_sum, .-prefix_sum
