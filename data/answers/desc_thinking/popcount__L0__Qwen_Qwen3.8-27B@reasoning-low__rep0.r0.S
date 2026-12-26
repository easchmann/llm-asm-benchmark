	.globl popcount
	.type popcount, @function

popcount:
	# rdi = n, rsi = a, rdx = counts
	testq %rdi, %rdi
	jz .Ldone

.Lloop:
	movq (%rsi), %rax
	popcntq %rax, %rax
	movq %rax, (%rdx)
	addq $8, %rsi
	addq $8, %rdx
	decq %rdi
	jnz .Lloop

.Ldone:
	ret
