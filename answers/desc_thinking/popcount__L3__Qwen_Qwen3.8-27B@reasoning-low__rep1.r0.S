	.globl popcount
	.type popcount, @function

popcount:
	mov %rdi, %rcx
1:
	mov (%rsi), %rax
	popcnt %rax, %rax
	mov %rax, (%rdx)
	add $8, %rsi
	add $8, %rdx
	dec %rcx
	jnz 1b
	ret
