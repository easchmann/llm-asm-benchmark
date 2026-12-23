	.file	"axpy.S"

	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	# ABI:   rdi = n,  xmm0 = a,  rsi = x,  rdx = y
	# computes y[i] = a*x[i] + y[i] for i in [0, n)

	# --- setup -----------------------------------------------------------
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = [a,a,a,a] (xmm0 still holds a)

	movq		%rdi, %rcx
	shrq		$2, %rcx		# rcx = n/4  = number of vector iterations
	andl		$3, %edi		# rdi = n&3  = tail element count (0..3)

	testq		%rcx, %rcx
	jz		.Ltail			# n = 1,2,3 -> skip main loop

	# --- main loop: 4 doubles per iteration, 32-byte strides -------------
	.p2align 4
.Lloop:
	vmovupd		(%rsi), %ymm1		# x[4k .. 4k+3]
	vmovupd		(%rdx), %ymm2		# y[4k .. 4k+3] (y is an input too)
	vmulpd		%ymm0, %ymm1, %ymm1	# a * x
	vaddpd		%ymm1, %ymm2, %ymm2	# + y
	vmovupd		%ymm2, (%rdx)		# store back to y
	addq		$32, %rsi
	addq		$32, %rdx
	decq		%rcx
	jnz		.Lloop

	# --- tail: r = n & 3 remaining elements at [%rsi] / [%rdx] -----------
.Ltail:
	cmpq		$2, %rdi
	jb		.Lscalar		# r is 0 or 1 -> skip the 2-wide step

	vmovupd		(%rsi), %xmm1		# 2 remaining-or-more doubles of x
	vmulpd		%xmm0, %xmm1, %xmm1	# xmm0 = [a,a]
	vaddpd		(%rdx), %xmm1, %xmm1	# add 2 doubles of y (exactly 16 bytes)
	vmovupd		%xmm1, (%rdx)
	addq		$16, %rsi
	addq		$16, %rdx
	subq		$2, %rdi
	jz		.Ldone

.Lscalar:
	testq		%rdi, %rdi
	jz		.Ldone
	vmulsd		(%rsi), %xmm0, %xmm1	# xmm0[0] == a
	vaddsd		(%rdx), %xmm1, %xmm1
	vmovsd		%xmm1, (%rdx)

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
