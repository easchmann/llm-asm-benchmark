	.globl popcount
	.type popcount, @function

popcount:
	mov $0x5555555555555555, %r10
	mov $0x3333333333333333, %r11
	mov $0x0F0F0F0F0F0F0F0F, %r12
	mov %rdi, %r13
	jmp .Ltest

.Lloop:
	mov (%rsi), %rax
	mov %rax, %rcx
	shr $1, %rcx
	and %r10, %rcx
	sub %rcx, %rax

	mov %rax, %rcx
	shr $2, %rcx
	and %r11, %rcx
	mov %rax, %r8
	and %r11, %r8
	add %rcx, %r8

	mov %r8, %rcx
	shr $4, %rcx
	add %rcx, %r8
	and %r12, %r8

	mov %r8, %rcx
	shr $8, %rcx
	add %rcx, %r8

	mov %r8, %rcx
	shr $16, %rcx
	add %rcx, %r8

	mov %r8, %rcx
	shr $32, %rcx
	add %rcx, %r8

	and $0x3F, %r8

	mov %r8, (%rdx)

	add $8, %rsi
	add $8, %rdx
	dec %r13

.Ltest:
	jnz .Lloop
	ret
