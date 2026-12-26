	.text
	.globl	scal
	.type	scal, @function
scal:
	movq	%rdi, %rax
	shrq	$2, %rax                # RAX = n / 4
	movq	%rdi, %rcx
	andq	$3, %rcx                # RCX = n % 4

	vbroadcastsd	%xmm0, %ymm1    # YMM1 = { a, a, a, a }

	testq	%rax, %rax
	je	.Lremainder_test

	.p2align	4
.Lvector_loop:
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi)
	addq	$32, %rsi
	decq	%rax
	jne	.Lvector_loop

.Lremainder_test:
	testq	%rcx, %rcx
	je	.Ldone

	.p2align	4
.Lremainder_loop:
	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi)
	addq	$8, %rsi
	decq	%rcx
	jne	.Lremainder_loop

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
