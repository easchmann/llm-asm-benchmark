	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# rax = n rounded down to a multiple of four.
	movq	%rdi, %rax
	andq	$-4, %rax

	# r10 = i, r9 = pointer to row i of A.
	xorl	%r10d, %r10d

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2
	vbroadcastsd	(%r8,%r10,8), %ymm3
	xorl	%r11d, %r11d

	testq	%rax, %rax
	je	.Lreduce

	.p2align	4
.Lvector_loop:
	# ymm4 = A[i][j..j+3].
	vmovupd	(%r9,%r11,8), %ymm4

	# Accumulate A[i][j..j+3] * y_1[j..j+3].
	vmulpd	(%rcx,%r11,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	# Add A[i][j..j+3] * y_2[i] to x2[j..j+3].
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	(%rdx,%r11,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%rdx,%r11,8)

	addq	$4, %r11
	cmpq	%rax, %r11
	jb	.Lvector_loop

.Lreduce:
	# Reduce the four dot-product lanes to xmm2[0].
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	cmpq	%rdi, %r11
	jae	.Lrow_done

	.p2align	4
.Lscalar_loop:
	vmovsd	(%r9,%r11,8), %xmm4

	vmulsd	(%rcx,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	(%rdx,%r11,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rdx,%r11,8)

	incq	%r11
	cmpq	%rdi, %r11
	jb	.Lscalar_loop

.Lrow_done:
	vaddsd	(%rsi,%r10,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%r10,8)

	incq	%r10
	leaq	(%r9,%rdi,8), %r9
	cmpq	%rdi, %r10
	jb	.Lrow_loop

	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
