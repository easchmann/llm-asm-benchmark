	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	# ymm0 = [a, a, a, a]; xmm0 keeps scalar a for the remainder loop
	vbroadcastsd	%xmm0, %ymm0

	# rcx = i = 0
	xorl	%ecx, %ecx

	# r8 = n rounded down to a multiple of 4 (n & -4)
	movq	%rdi, %r8
	andq	$-4, %r8

	# Vector loop: process 4 doubles per iteration while i < r8
.Lvec_loop:
	cmpq	%r8, %rcx
	jge	.Lvec_done
	vmovupd	(%rsi,%rcx,8), %ymm1	# ymm1 = x[i..i+3]
	vmovupd	(%rdx,%rcx,8), %ymm2	# ymm2 = y[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# ymm1 = a * x[i..i+3]
	vaddpd	%ymm1, %ymm2, %ymm2	# ymm2 = a * x[i..i+3] + y[i..i+3]
	vmovupd	%ymm2, (%rdx,%rcx,8)	# store y[i..i+3]
	addq	$4, %rcx
	jmp	.Lvec_loop
.Lvec_done:

	# Scalar remainder loop: process 1 double while i < n
.Lscalar_loop:
	cmpq	%rdi, %rcx
	jge	.Lscalar_done
	vmovsd	(%rsi,%rcx,8), %xmm1	# xmm1 = x[i]
	vmovsd	(%rdx,%rcx,8), %xmm2	# xmm2 = y[i]
	vmulsd	%xmm0, %xmm1, %xmm1	# xmm1 = a * x[i]
	vaddsd	%xmm1, %xmm2, %xmm2	# xmm2 = a * x[i] + y[i]
	vmovsd	%xmm2, (%rdx,%rcx,8)	# store y[i]
	addq	$1, %rcx
	jmp	.Lscalar_loop
.Lscalar_done:

	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
