	.text
	.globl	scal
	.type	scal, @function
scal:
	# rdi = n, xmm0 = a, rsi = x
	vbroadcastsd	%xmm0, %ymm1

	# Process 16 doubles per iteration.
	cmpq	$16, %rdi
	jb	.Lcheck_four
.Lloop_sixteen:
	vmulpd	0(%rsi), %ymm1, %ymm2
	vmulpd	32(%rsi), %ymm1, %ymm3
	vmulpd	64(%rsi), %ymm1, %ymm4
	vmulpd	96(%rsi), %ymm1, %ymm5
	vmovupd	%ymm2, 0(%rsi)
	vmovupd	%ymm3, 32(%rsi)
	vmovupd	%ymm4, 64(%rsi)
	vmovupd	%ymm5, 96(%rsi)
	addq	$128, %rsi
	subq	$16, %rdi
	cmpq	$16, %rdi
	jae	.Lloop_sixteen

	# Process four doubles per iteration.
.Lcheck_four:
	cmpq	$4, %rdi
	jb	.Lcheck_tail
.Lloop_four:
	vmulpd	(%rsi), %ymm1, %ymm2
	vmovupd	%ymm2, (%rsi)
	addq	$32, %rsi
	subq	$4, %rdi
	cmpq	$4, %rdi
	jae	.Lloop_four

	# Process the remaining zero to three doubles.
.Lcheck_tail:
	testq	%rdi, %rdi
	jz	.Ldone
.Ltail:
	vmulsd	(%rsi), %xmm0, %xmm2
	vmovsd	%xmm2, (%rsi)
	addq	$8, %rsi
	decq	%rdi
	jnz	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
