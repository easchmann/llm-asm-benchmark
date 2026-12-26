	.text
	.globl	scal
	.type	scal, @function
scal:
	# System V: n = rdi, a = xmm0, x = rdx
	vbroadcastsd	%xmm0, %ymm0		# broadcast a across 4 doubles
	movq		%rdx, %rsi		# running pointer
	movq		%rdi, %rcx		# remaining count

	cmpq		$4, %rcx
	jl		.Ltail

	.align 16
.Lvloop:
	vmovupd		(%rsi), %ymm1		# unaligned load of 4 doubles
	vmulpd		%ymm0, %ymm1, %ymm1	# scale
	vmovupd		%ymm1, (%rsi)		# store back
	addq		$32, %rsi
	subq		$4, %rcx
	cmpq		$4, %rcx
	jge		.Lvloop

.Ltail:
	testq		%rcx, %rcx
	jz		.Ldone

.Lsloop:
	vmovsd		(%rsi), %xmm1
	vmulsd		%xmm0, %xmm1, %xmm1
	vmovsd		%xmm1, (%rsi)
	addq		$8, %rsi
	decq		%rcx
	jnz		.Lsloop

.Ldone:
	vzeroupper
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
