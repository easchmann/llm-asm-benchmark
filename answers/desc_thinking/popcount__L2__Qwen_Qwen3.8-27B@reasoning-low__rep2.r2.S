	.globl popcount
	.type popcount, @function

popcount:
	movabs $0x5555555555555555, %r9
	movabs $0x3333333333333333, %r10
	movabs $0x0F0F0F0F0F0F0F0F, %r11
.Lloop:
	movq (%rsi), %rax
	movq %rax, %rcx
	shrq $1, %rcx
	andq %r9, %rcx
	subq %rcx, %rax
	movq %rax, %rcx
	shrq $2, %rcx
	andq %r10, %rcx
	andq %r10, %rax
	addq %rcx, %rax
	movq %rax, %rcx
	shrq $4, %rcx
	addq %rcx, %rax
	andq %r11, %rax
	movq %rax, %rcx
	shrq $8, %rcx
	addq %rcx, %rax
	movq %rax, %rcx
	shrq $16, %rcx
	addq %rcx, %rax
	movq %rax, %rcx
	shrq $32, %rcx
	addq %rcx, %rax
	andq $0x7F, %rax
	movq %rax, (%rdx)
	addq $8, %rsi
	addq $8, %rdx
	decq %rdi
	jnz .Lloop
	ret
