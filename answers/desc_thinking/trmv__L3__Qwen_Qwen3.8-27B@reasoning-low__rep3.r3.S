	.text
	.globl trmv
	.type trmv, @function

trmv:
	# rdi = n, rsi = L, rdx = x, rcx = y
	pushq	%r12
	pushq	%r13

	testq	%rdi, %rdi
	je	.Ldone

	movq	%rdi, %r12		# r12 = n
	xorq	%r8, %r8		# r8 = row index i

.Louter:
	# y[i] = dot(L[i*n + 0 .. i*n + i], x[0 .. i])
	movq	%r8, %r9
	imulq	%r12, %r9		# r9 = i * n
	leaq	(%rsi, %r9, 8), %r9	# r9 = &L[i*n]

	movq	%rdx, %r10		# r10 = &x[0]
	movq	%r8, %r11
	incq	%r11			# r11 = i+1 (dot length)

	# Number of 4-double groups
	movq	%r11, %r13
	shrq	$2, %r13		# r13 = (i+1) / 4

	vpxor	%ymm0, %ymm0, %ymm0	# zero accumulator

	testq	%r13, %r13
	jz	.Ltail

.Lvec:
	vmovupd	(%r9), %ymm4
	vmulpd	(%r10), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %r9
	addq	$32, %r10
	decq	%r13
	jnz	.Lvec

.Ltail:
	# Horizontal sum of ymm0 (4 doubles) into xmm0
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = [c, d]
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0 = [a+c, b+d]
	movhlps	%xmm0, %xmm1			# xmm1[0] = b+d
	addsd	%xmm1, %xmm0			# xmm0[0] = a+b+c+d

	# Scalar remainder (0..3 elements)
	movq	%r11, %r13
	andq	$3, %r13
	testq	%r13, %r13
	jz	.Lstore

.Ltail_loop:
	vmovsd	(%r9), %xmm1
	vmulsd	(%r10), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %r9
	addq	$8, %r10
	decq	%r13
	jnz	.Ltail_loop

.Lstore:
	vmovsd	%xmm0, (%rcx, %r8, 8)

	incq	%r8
	cmpq	%r12, %r8
	jb	.Louter

.Ldone:
	popq	%r13
	popq	%r12
	ret

.size trmv, .-trmv
