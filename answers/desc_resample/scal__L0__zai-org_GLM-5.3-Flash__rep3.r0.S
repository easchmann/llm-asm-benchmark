# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x
# Vectorized with AVX (256-bit): processes 4 doubles per iteration,
# then a scalar loop for the remainder (n % 4).

	.text
	.globl	scal
	.type	scal, @function
scal:
	# Broadcast the scalar multiplier to all lanes of ymm0
	vbroadcastsd	%xmm0, %ymm0

	# rcx = remaining element count
	movq	%rdi, %rcx

.Lloop4:
	# Process 4 doubles at a time while n >= 4
	cmpq	$4, %rcx
	jl	.Ltail

	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)
	addq	$32, %rsi
	subq	$4, %rcx
	jmp	.Lloop4

.Ltail:
	# Handle the remaining 1..3 elements one scalar double at a time
	testq	%rcx, %rcx
	je	.Ldone

	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rcx
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret

	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
