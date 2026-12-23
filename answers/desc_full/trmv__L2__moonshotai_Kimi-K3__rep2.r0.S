	.text
	.globl	trmv
	.type	trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
#   y[i] = sum_{j=0..i} L[i*n + j] * x[j]
trmv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	xorl	%ebx, %ebx		# i = 0
.Lrow:
	cmpq	%rdi, %rbx
	jge	.Ldone

	# r12 = pointer to start of row i: L + i*n
	movq	%rbx, %rax
	imulq	%rdi, %rax
	leaq	(%rsi,%rax,8), %r12

	leaq	-3(%rbx), %r14		# vector loop limit = i - 3
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0
	xorl	%r13d, %r13d		# j = 0

	# process 4 columns at a time while j <= i - 3
.Lvec:
	cmpq	%r14, %r13
	jg	.Lvecend
	vmovupd	(%r12,%r13,8), %ymm1
	vmulpd	(%rdx,%r13,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r13
	jmp	.Lvec
.Lvecend:

	# reduce ymm0 to a scalar in xmm0[0]
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0

	# scalar remainder while j <= i
.Lscalar:
	cmpq	%rbx, %r13
	jg	.Lstore
	vmovsd	(%r12,%r13,8), %xmm1
	vmulsd	(%rdx,%r13,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %r13
	jmp	.Lscalar
.Lstore:

	vmovsd	%xmm0, (%rcx,%rbx,8)	# y[i] = dot product
	addq	$1, %rbx
	jmp	.Lrow

.Ldone:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	trmv, .-trmv

	.section .note.GNU-stack,"",@progbits
