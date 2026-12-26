	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# rdi = n, rsi = a, rdx = out
	movq $0, %rcx          # rcx = index i
	movq $0, %rax          # rax = running sum s

.Lloop:
	cmpq %rdi, %rcx       # compare i with n
	jge .Ldone

	# s = s + a[i]
	movq (%rsi,%rcx,8), %r8
	addq %r8, %rax

	# out[i] = s
	movq %rax, (%rdx,%rcx,8)

	incq %rcx
	jmp .Lloop

.Ldone:
	ret

	.size prefix_sum, .-prefix_sum
