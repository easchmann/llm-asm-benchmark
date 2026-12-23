	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	xorl	%r8d, %r8d              # i = 0
	movq	%rsi, %r9               # current row of L

.Lrow:
	leaq	1(%r8), %r10            # row length = i + 1
	xorl	%eax, %eax              # j = 0
	cmpq	$8, %r10
	jae	.Lvector_row

	# Scalar path for short rows.
	vxorpd	%xmm0, %xmm0, %xmm0
.Lscalar_loop:
	vmovsd	(%r9,%rax,8), %xmm1
	vmulsd	(%rdx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	cmpq	%r10, %rax
	jb	.Lscalar_loop
	vmovsd	%xmm0, (%rcx,%r8,8)
	jmp	.Lnext_row

.Lvector_row:
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# Process 16 elements per iteration using four accumulators.
	movq	%r10, %r11
	andq	$-16, %r11
	testq	%r11, %r11
	jz	.Lprepare_vec4

.Lloop16:
	vmovupd	(%r9,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%r9,%rax,8), %ymm4
	vmulpd	32(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%r9,%rax,8), %ymm4
	vmulpd	64(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%r9,%rax,8), %ymm4
	vmulpd	96(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$16, %rax
	cmpq	%r11, %rax
	jb	.Lloop16

.Lprepare_vec4:
	# Process remaining complete groups of four elements.
	movq	%r10, %r11
	andq	$-4, %r11
	cmpq	%r11, %rax
	jae	.Lreduce

.Lloop4:
	vmovupd	(%r9,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lloop4

.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# At most three scalar elements remain.
	cmpq	%r10, %rax
	jae	.Lstore_vector
.Ltail:
	vmovsd	(%r9,%rax,8), %xmm4
	vmulsd	(%rdx,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	incq	%rax
	cmpq	%r10, %rax
	jb	.Ltail

.Lstore_vector:
	vmovsd	%xmm0, (%rcx,%r8,8)

.Lnext_row:
	leaq	(%r9,%rdi,8), %r9       # advance L by one row
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Lrow

	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
