	.globl scal
	.type scal, @function

scal:
	# rdi = n, xmm0 = a, rsi = x
	test %rdi, %rdi
	jle .Ldone

.Lloop:
	vmulsd (%rsi), %xmm0, %xmm1
	vmovsd %xmm1, (%rsi)
	add $8, %rsi
	dec %rdi
	jnz .Lloop

.Ldone:
	ret
