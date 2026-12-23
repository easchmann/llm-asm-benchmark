	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%rbx

	# RBX = row stride in bytes, R11 = n rounded down to a multiple of 4.
	movq	%rdi, %rbx
	shlq	$3, %rbx
	movq	%rdi, %r11
	andq	$-4, %r11

	xorl	%r10d, %r10d		# i = 0

.Lrow_loop:
	vbroadcastsd	(%r8,%r10,8), %ymm3
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		# j = 0

	testq	%r11, %r11
	je	.Lreduce

.Lvector_loop:
	vmovupd	(%r9,%rax,8), %ymm1
	vmovupd	(%rcx,%rax,8), %ymm2

	# Accumulate four lanes of A[i,j] * y_1[j].
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	# x2[j:j+4] += A[i,j:j+4] * y_2[i].
	vmulpd	%ymm3, %ymm1, %ymm1
	vmovupd	(%rdx,%rax,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%rax,8)

	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lvector_loop

.Lreduce:
	# Horizontally sum the four dot-product accumulator lanes.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	cmpq	%rdi, %rax
	jae	.Lrow_done

.Lscalar_tail:
	vmovsd	(%r9,%rax,8), %xmm1
	vmovsd	(%rcx,%rax,8), %xmm2

	vmulsd	%xmm2, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	vmulsd	%xmm3, %xmm1, %xmm1
	vmovsd	(%rdx,%rax,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%rax,8)

	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lscalar_tail

.Lrow_done:
	vmovsd	(%rsi,%r10,8), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%r10,8)

	addq	%rbx, %r9
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lrow_loop

	vzeroupper
	popq	%rbx
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
