	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# rdi = n
	# rsi = a
	# rdx = out
	# rax = running sum (initialized to 0)
	# rcx = index i

	movq $0, %rax        # running sum = 0
	movq $0, %rcx        # i = 0

.Lloop:
	movq (%rsi, %rcx, 8), %r8   # r8 = a[i]
	addq %r8, %rax              # rax += a[i]
	movq %rax, (%rdx, %rcx, 8)  # out[i] = rax
	incq %rcx
	cmpq %rdi, %rcx
	jl .Lloop

	ret

	.size prefix_sum, .-prefix_sum
