	.text
	.globl	dot
	.type	dot, @function

# double dot(long n, const double *x, const double *y)
#   %rdi = n, %rsi = x, %rdx = y
#   returns dot product in %xmm0
#   %rax = element index, %rcx = current loop bound
#   %ymm0-%ymm3 = vector accumulators, %ymm4/%xmm4 = temporary

dot:
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator 0
	vxorpd	%ymm1, %ymm1, %ymm1	# accumulator 1
	vxorpd	%ymm2, %ymm2, %ymm2	# accumulator 2
	vxorpd	%ymm3, %ymm3, %ymm3	# accumulator 3
	xorl	%eax, %eax		# i = 0
	movq	%rdi, %rcx
	andq	$-16, %rcx		# rcx = n rounded down to multiple of 16

	# main loop: 16 elements (4 x 4-wide vectors) per iteration
.Lmain_loop:
	cmpq	%rcx, %rax
	jge	.Lmain_done
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0	# elements i+0..i+3
	vmovupd	32(%rsi,%rax,8), %ymm4
	vmulpd	32(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1	# elements i+4..i+7
	vmovupd	64(%rsi,%rax,8), %ymm4
	vmulpd	64(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2	# elements i+8..i+11
	vmovupd	96(%rsi,%rax,8), %ymm4
	vmulpd	96(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3	# elements i+12..i+15
	addq	$16, %rax
	jmp	.Lmain_loop
.Lmain_done:

	# vector remainder loop: 4 elements per iteration (0-3 times)
	movq	%rdi, %rcx
	andq	$-4, %rcx		# rcx = n rounded down to multiple of 4
.Lrem4_loop:
	cmpq	%rcx, %rax
	jge	.Lrem4_done
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Lrem4_loop
.Lrem4_done:

	# combine the four accumulators into %ymm0
	vaddpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	# horizontal reduction of %ymm0 to a scalar in %xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# lanes: l0+l2, l1+l3
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# scalar partial sum

	# scalar tail: 0-3 remaining elements
.Ltail_loop:
	cmpq	%rdi, %rax
	jge	.Ltail_done
	vmovsd	(%rsi,%rax,8), %xmm4
	vmulsd	(%rdx,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	incq	%rax
	jmp	.Ltail_loop
.Ltail_done:

	vzeroupper			# avoid AVX/SSE transition penalties
	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
