	.section .rodata
	.p2align 4
.Lmask_5555:
	.quad 0x5555555555555555, 0x5555555555555555
.Lmask_3333:
	.quad 0x3333333333333333, 0x3333333333333333
.Lmask_0f0f:
	.quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f

	.text
	.globl popcount
	.type popcount, @function
popcount:
	# Process two 64-bit elements at a time with SSE2.
	movq %rdi, %r8
	andq $-2, %r8
	xorl %ecx, %ecx
	testq %r8, %r8
	je .Ltail

	movdqa .Lmask_5555(%rip), %xmm2
	movdqa .Lmask_3333(%rip), %xmm3
	movdqa .Lmask_0f0f(%rip), %xmm4
	pxor %xmm5, %xmm5

.Lvector_loop:
	movdqu (%rsi,%rcx,8), %xmm0

	# x -= (x >> 1) & 0x5555...
	movdqa %xmm0, %xmm1
	psrlq $1, %xmm1
	pand %xmm2, %xmm1
	psubq %xmm1, %xmm0

	# x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
	movdqa %xmm0, %xmm1
	psrlq $2, %xmm1
	pand %xmm3, %xmm0
	pand %xmm3, %xmm1
	paddq %xmm1, %xmm0

	# Each byte now contains its own bit count after this step.
	movdqa %xmm0, %xmm1
	psrlq $4, %xmm1
	paddq %xmm1, %xmm0
	pand %xmm4, %xmm0

	# Sum the eight bytes in each 64-bit lane.
	psadbw %xmm5, %xmm0
	movdqu %xmm0, (%rdx,%rcx,8)

	addq $2, %rcx
	cmpq %r8, %rcx
	jb .Lvector_loop

.Ltail:
	# At most one element remains.
	cmpq %rdi, %rcx
	jae .Ldone

	movq (%rsi,%rcx,8), %rax

	movq %rax, %r8
	shrq $1, %r8
	movabsq $0x5555555555555555, %r9
	andq %r9, %r8
	subq %r8, %rax

	movq %rax, %r8
	shrq $2, %r8
	movabsq $0x3333333333333333, %r9
	andq %r9, %rax
	andq %r9, %r8
	addq %r8, %rax

	movq %rax, %r8
	shrq $4, %r8
	addq %r8, %rax
	movabsq $0x0f0f0f0f0f0f0f0f, %r9
	andq %r9, %rax

	movabsq $0x0101010101010101, %r9
	imulq %r9, %rax
	shrq $56, %rax
	movq %rax, (%rdx,%rcx,8)

.Ldone:
	ret
	.size popcount, .-popcount

	.section .note.GNU-stack,"",@progbits
