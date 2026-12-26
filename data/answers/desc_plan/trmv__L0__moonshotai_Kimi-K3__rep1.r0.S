	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	lea	0(,%rdi,8), %r11		# r11 = 8*n  (row stride in bytes)
	movq	%rsi, %r10			# r10 = &L[0]  (current row)
	xorl	%r8d, %r8d			# i = 0
	testq	%rdi, %rdi
	jle	.Ldone				# defensive; contract says n >= 1

.Louter:
	# rax = vector-phase byte bound = 8 * ((i+1) & ~3)
	leaq	1(%r8), %rax
	andq	$-4, %rax
	leaq	0(,%rax,8), %rax

	vxorpd	%ymm0, %ymm0, %ymm0		# vector accumulator = 0
	xorl	%r9d, %r9d			# r9 = 8*j = 0

	# ---- vector inner loop: 4 doubles per iteration ----
	jmp	.Lvtest
.Lvloop:
	vmovupd	(%r10,%r9), %ymm1		# L[i*n+j .. j+3]
	vmovupd	(%rdx,%r9), %ymm2		# x[j .. j+3]
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %r9
.Lvtest:
	cmpq	%rax, %r9
	jb	.Lvloop

	# ---- horizontal reduction: ymm0 -> low double of xmm0 ----
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0		# lanes 0+2, 1+3
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0		# low = lane sum

	# rax = tail byte bound = 8*(i+1)
	leaq	1(%r8), %rax
	shlq	$3, %rax

	# ---- scalar tail loop: remaining (i+1) & 3 elements ----
	jmp	.Lttest
.Ltloop:
	vmovsd	(%r10,%r9), %xmm1		# L[i*n+j]
	vmulsd	(%rdx,%r9), %xmm1, %xmm1	# * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %r9
.Lttest:
	cmpq	%rax, %r9
	jb	.Ltloop

	vmovsd	%xmm0, (%rcx,%r8,8)		# y[i] = result

	addq	%r11, %r10			# next row of L
	incq	%r8
	cmpq	%rdi, %r8
	jl	.Louter

.Ldone:
	vzeroupper
	ret
	.size	trmv, .-trmv

	.section .note.GNU-stack,"",@progbits
