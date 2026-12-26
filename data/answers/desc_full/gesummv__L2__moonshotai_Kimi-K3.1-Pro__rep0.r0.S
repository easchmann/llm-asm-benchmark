	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# rdi = n, xmm0 = alpha, xmm1 = beta
	# rsi = A, rdx = B, r8 = x, r9 = y
	# rcx and r10 are used as loop temporaries; tmp is not needed.

	leaq	0(,%rdi,8), %r11	# row stride in bytes
	movq	%rdi, %rcx
	andq	$-4, %rcx		# largest multiple of 4 not exceeding n
	xorl	%eax, %eax		# i = 0

	.p2align 4
.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2	# four partial sums for A*x
	vxorpd	%ymm3, %ymm3, %ymm3	# four partial sums for B*x
	xorl	%r10d, %r10d		# j = 0

	.p2align 4
.Lvector_loop:
	cmpq	%rcx, %r10
	jae	.Lreduce

	vmovupd	(%r8,%r10,8), %ymm4
	vmovupd	(%rsi,%r10,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	(%rdx,%r10,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$4, %r10
	jmp	.Lvector_loop

.Lreduce:
	# Reduce each set of four partial sums to a scalar in xmm2/xmm3.
	vextractf128	$1, %ymm2, %xmm5
	vaddpd	%xmm5, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	.p2align 4
.Ltail:
	cmpq	%rdi, %r10
	jae	.Lfinish_row

	vmovsd	(%r8,%r10,8), %xmm4
	vmulsd	(%rsi,%r10,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vmovsd	(%r8,%r10,8), %xmm4
	vmulsd	(%rdx,%r10,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	incq	%r10
	jmp	.Ltail

.Lfinish_row:
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * (A*x)[i]
	vmulsd	%xmm1, %xmm3, %xmm3	# beta  * (B*x)[i]
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%rax,8)

	addq	%r11, %rsi		# advance to the next row of A
	addq	%r11, %rdx		# advance to the next row of B
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lrow

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
