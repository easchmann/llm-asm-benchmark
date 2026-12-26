	.text
	.globl	axpy
	.type	axpy, @function
# void axpy(long n, double a, const double *x, double *y)
#   rdi = n, xmm0 = a, rsi = x, rdx = y
axpy:
	testq	%rdi, %rdi
	jle	.Ldone

	vbroadcastsd	%xmm0, %ymm1		# ymm1 = [a,a,a,a]
	xorq	%rcx, %rcx			# i = 0

	movq	%rdi, %r8
	andq	$-16, %r8			# number of elements in 16-wide body
	jz	.Lbody4

.Lloop16:
	vmovupd	(%rsi,%rcx,8), %ymm2
	vmovupd	32(%rsi,%rcx,8), %ymm3
	vmovupd	64(%rsi,%rcx,8), %ymm4
	vmovupd	96(%rsi,%rcx,8), %ymm5
	vmovupd	(%rdx,%rcx,8), %ymm6
	vmovupd	32(%rdx,%rcx,8), %ymm7
	vmovupd	64(%rdx,%rcx,8), %ymm8
	vmovupd	96(%rdx,%rcx,8), %ymm9
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vmulpd	%ymm1, %ymm4, %ymm4
	vmulpd	%ymm1, %ymm5, %ymm5
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	vaddpd	%ymm8, %ymm4, %ymm4
	vaddpd	%ymm9, %ymm5, %ymm5
	vmovupd	%ymm2, (%rdx,%rcx,8)
	vmovupd	%ymm3, 32(%rdx,%rcx,8)
	vmovupd	%ymm4, 64(%rdx,%rcx,8)
	vmovupd	%ymm5, 96(%rdx,%rcx,8)
	addq	$16, %rcx
	cmpq	%r8, %rcx
	jb	.Lloop16

.Lbody4:
	movq	%rdi, %r8
	andq	$-4, %r8			# number of elements in 4-wide body
	cmpq	%r8, %rcx
	jae	.Ltail

.Lloop4:
	vmovupd	(%rsi,%rcx,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rdx,%rcx,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%rcx,8)
	addq	$4, %rcx
	cmpq	%r8, %rcx
	jb	.Lloop4

.Ltail:
	cmpq	%rdi, %rcx
	jae	.Lout

.Lloop1:
	vmovsd	(%rsi,%rcx,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%rdx,%rcx,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%rcx,8)
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Lloop1

.Lout:
	vzeroupper
.Ldone:
	ret
	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
