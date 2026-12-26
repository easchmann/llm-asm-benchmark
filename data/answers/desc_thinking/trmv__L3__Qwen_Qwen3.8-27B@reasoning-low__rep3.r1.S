	.text
	.globl trmv
	.type trmv, @function

trmv:
	# rdi = n, rsi = L, rdx = x, rcx = y
	pushq	%r12
	pushq	%r13

	testq	%rdi, %rdi
	je	.Ldone

	movq	%rdi, %r12	# r12 = n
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
	shrl	$2, %r13

	xorps	%ymm0, %ymm0
	xorps	%ymm1, %ymm1
	xorps	%ymm2, %ymm2
	xorps	%ymm3, %ymm3

	testq	%r13, %r13
	jz	.Ltail

.Lvec:
	vmovupd	(%r9), %ymm4
	vmulpd	(%r10), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%r9), %ymm5
	vmulpd	32(%r10), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	vmovupd	64(%r9), %ymm6
	vmulpd	64(%r10), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2

	vmovupd	96(%r9), %ymm7
	vmulpd	96(%r10), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$128, %r9
	addq	$128, %r10
	decq	%r13
	jnz	.Lvec

.Ltail:
	# Horizontal sum of four YMM accumulators into xmm0
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	addpd	%xmm1, %xmm0, %xmm0
	# xmm0 = [lo, hi]; do final scalar add
	movhlps	%xmm1, %xmm0	# xmm0=[lo,lo], xmm1=[hi,lo]
	addsd	%xmm1, %xmm0	# xmm0=[lo+hi, lo]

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
