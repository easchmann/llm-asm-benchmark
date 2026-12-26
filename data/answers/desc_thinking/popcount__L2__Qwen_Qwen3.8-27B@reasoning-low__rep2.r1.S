	.globl popcount
	.type popcount, @function

popcount:
	mov $0x5555555555555555, %r9
	mov $0x3333333333333333, %r10
	mov $0x0F0F0F0F0F0F0F0F, %r11
	jmp .Ltest

.Lloop:
	mov (%rsi), %rax
	mov %rax, %rcx
	shr $1, %rcx
	and %r9, %rcx
	sub %rcx, %rax

	mov %rax, %rcx
	shr $2, %rcx
	and %r10, %rcx
	mov %rax, %r8
	and %r10, %r8
	add %rcx, %r8

	mov %r8, %rcx
	shr $4, %rcx
	add %rcx, %r8
	and %r11, %r8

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
	dec %rdi

.Ltest:
	jnz .Lloop
	ret
