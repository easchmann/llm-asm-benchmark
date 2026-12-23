	.text
	.globl	scal
	.type	scal, @function
scal:
	# rdi = n, xmm0 = a, rsi = x
	testq	%rdi, %rdi
	jle	.Ldone

	vbroadcastsd	%xmm0, %ymm1	# ymm1 = [a,a,a,a]
	xorq	%rax, %rax		# index i = 0

	# ---- main loop: 16 doubles per iteration ----
	movq	%rdi, %rdx
	andq	$-16, %rdx		# rdx = n rounded down to multiple of 16
	jz	.Ltail8
.Lloop16:
	vmulpd	(%rsi,%rax,8), %ymm1, %ymm2
	vmulpd	32(%rsi,%rax,8), %ymm1, %ymm3
	vmulpd	64(%rsi,%rax,8), %ymm1, %ymm4
	vmulpd	96(%rsi,%rax,8), %ymm1, %ymm5
	vmovupd	%ymm2, (%rsi,%rax,8)
	vmovupd	%ymm3, 32(%rsi,%rax,8)
	vmovupd	%ymm4, 64(%rsi,%rax,8)
	vmovupd	%ymm5, 96(%rsi,%rax,8)
	addq	$16, %rax
	cmpq	%rdx, %rax
	jb	.Lloop16

	# ---- 8 doubles ----
.Ltail8:
	movq	%rdi, %rdx
	subq	%rax, %rdx		# remaining elements
	cmpq	$8, %rdx
	jb	.Ltail4
	vmulpd	(%rsi,%rax,8), %ymm1, %ymm2
	vmulpd	32(%rsi,%rax,8), %ymm1, %ymm3
	vmovupd	%ymm2, (%rsi,%rax,8)
	vmovupd	%ymm3, 32(%rsi,%rax,8)
	addq	$8, %rax

	# ---- 4 doubles ----
.Ltail4:
	movq	%rdi, %rdx
	subq	%rax, %rdx
	cmpq	$4, %rdx
	jb	.Ltail2
	vmulpd	(%rsi,%rax,8), %ymm1, %ymm2
	vmovupd	%ymm2, (%rsi,%rax,8)
	addq	$4, %rax

	# ---- 2 doubles ----
.Ltail2:
	movq	%rdi, %rdx
	subq	%rax, %rdx
	cmpq	$2, %rdx
	jb	.Ltail1
	vmulpd	(%rsi,%rax,8), %xmm1, %xmm2
	vmovupd	%xmm2, (%rsi,%rax,8)
	addq	$2, %rax

	# ---- 1 double ----
.Ltail1:
	cmpq	%rdi, %rax
	jae	.Lend
	vmulsd	(%rsi,%rax,8), %xmm1, %xmm2
	vmovsd	%xmm2, (%rsi,%rax,8)

.Lend:
	vzeroupper
.Ldone:
	ret
	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
