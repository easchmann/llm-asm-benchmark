	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# rcx = row stride in bytes, rax = n rounded down to a multiple of 4
	leaq	(,%rdi,8), %rcx
	movq	%rdi, %rax
	andq	$-4, %rax
	movq	%rdi, %r10		# number of rows remaining

	.p2align 4
.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2	# A-row dot-product accumulator
	vxorpd	%ymm3, %ymm3, %ymm3	# B-row dot-product accumulator
	xorl	%r11d, %r11d		# column index

	cmpq	%rax, %r11
	jae	.Lreduce

	.p2align 4
.Lvector_loop:
	vmovupd	(%r8,%r11,8), %ymm4	# x[j:j+4]
	vmulpd	(%rsi,%r11,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	(%rdx,%r11,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$4, %r11
	cmpq	%rax, %r11
	jb	.Lvector_loop

.Lreduce:
	# Horizontal sum of the A accumulator.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	# Horizontal sum of the B accumulator.
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	# Handle the remaining zero to three columns.
	cmpq	%rdi, %r11
	jae	.Lscale

	.p2align 4
.Lscalar_loop:
	vmovsd	(%rsi,%r11,8), %xmm4
	vmulsd	(%r8,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vmovsd	(%rdx,%r11,8), %xmm4
	vmulsd	(%r8,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	incq	%r11
	cmpq	%rdi, %r11
	jb	.Lscalar_loop

.Lscale:
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * (A-row dot x)
	vmulsd	%xmm1, %xmm3, %xmm3	# beta  * (B-row dot x)
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)

	addq	$8, %r9
	addq	%rcx, %rsi
	addq	%rcx, %rdx
	decq	%r10
	jnz	.Lrow

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
