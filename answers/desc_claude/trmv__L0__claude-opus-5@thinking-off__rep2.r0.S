	.text
	.globl trmv
	.type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
	testq	%rdi, %rdi
	jle	.Ldone

	pushq	%rbx
	pushq	%rbp
	pushq	%r12

	movq	%rsi, %r8		# row pointer = L
	xorq	%r9, %r9		# i = 0
	leaq	0(,%rdi,8), %r10	# row stride in bytes = n*8

.Lrow:
	# len = i + 1 elements to process from x[0..i]
	leaq	1(%r9), %r11		# len
	xorq	%rbx, %rbx		# j = 0

	vxorpd	%xmm0, %xmm0, %xmm0	# acc0
	vxorpd	%xmm1, %xmm1, %xmm1	# acc1 (ymm)
	vxorpd	%xmm2, %xmm2, %xmm2	# acc2
	vxorpd	%xmm3, %xmm3, %xmm3	# acc3
	vxorpd	%xmm4, %xmm4, %xmm4	# acc4

	# main loop: 16 doubles at a time
	movq	%r11, %rbp
	andq	$-16, %rbp		# limit16
	cmpq	$0, %rbp
	je	.Ltail4_setup

.Lloop16:
	vmovupd	0(%r8,%rbx,8), %ymm5
	vmovupd	32(%r8,%rbx,8), %ymm6
	vmovupd	64(%r8,%rbx,8), %ymm7
	vmovupd	96(%r8,%rbx,8), %ymm8

	vmovupd	0(%rdx,%rbx,8), %ymm9
	vmovupd	32(%rdx,%rbx,8), %ymm10
	vmovupd	64(%rdx,%rbx,8), %ymm11
	vmovupd	96(%rdx,%rbx,8), %ymm12

	vmulpd	%ymm9, %ymm5, %ymm5
	vmulpd	%ymm10, %ymm6, %ymm6
	vmulpd	%ymm11, %ymm7, %ymm7
	vmulpd	%ymm12, %ymm8, %ymm8

	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	vaddpd	%ymm8, %ymm4, %ymm4

	addq	$16, %rbx
	cmpq	%rbp, %rbx
	jb	.Lloop16

.Ltail4_setup:
	# combine ymm accumulators
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1

	# remaining 4-element chunks
	movq	%r11, %rbp
	andq	$-4, %rbp		# limit4
	cmpq	%rbp, %rbx
	jae	.Ltail1_setup

.Lloop4:
	vmovupd	0(%r8,%rbx,8), %ymm5
	vmovupd	0(%rdx,%rbx,8), %ymm9
	vmulpd	%ymm9, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	addq	$4, %rbx
	cmpq	%rbp, %rbx
	jb	.Lloop4

.Ltail1_setup:
	# horizontal sum of ymm1 into xmm0
	vextractf128 $1, %ymm1, %xmm5
	vaddpd	%xmm5, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm5
	vaddsd	%xmm5, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	cmpq	%r11, %rbx
	jae	.Lstore

.Lloop1:
	vmovsd	0(%r8,%rbx,8), %xmm5
	vmovsd	0(%rdx,%rbx,8), %xmm6
	vmulsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	addq	$1, %rbx
	cmpq	%r11, %rbx
	jb	.Lloop1

.Lstore:
	vmovsd	%xmm0, 0(%rcx,%r9,8)

	addq	%r10, %r8		# next row
	addq	$1, %r9
	cmpq	%rdi, %r9
	jb	.Lrow

	vzeroupper
	popq	%r12
	popq	%rbp
	popq	%rbx
.Ldone:
	ret

	.size trmv, .-trmv
	.section .note.GNU-stack,"",@progbits
