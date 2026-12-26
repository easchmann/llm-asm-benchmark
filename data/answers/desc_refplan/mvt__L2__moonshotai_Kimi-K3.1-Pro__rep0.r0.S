	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# rax = n rounded down to a multiple of four
	movq	%rdi, %rax
	andq	$-4, %rax

	xorl	%r10d, %r10d		# i = 0

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# dot-product accumulator
	vbroadcastsd (%r8,%r10,8), %ymm3	# y_2[i] in all lanes

	xorl	%r11d, %r11d		# j = 0
	cmpq	%rax, %r11
	jae	.Lreduce

.Lvector_loop:
	vmovupd	(%r9,%r11,8), %ymm4	# A[i][j..j+3]
	vmovupd	(%rcx,%r11,8), %ymm5	# y_1[j..j+3]

	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmulpd	%ymm3, %ymm4, %ymm4	# A[i][j..j+3] * y_2[i]
	vmovupd	(%rdx,%r11,8), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rdx,%r11,8)

	addq	$4, %r11
	cmpq	%rax, %r11
	jb	.Lvector_loop

.Lreduce:
	# Reduce the four dot-product lanes to xmm2[0].
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

.Ltail_test:
	cmpq	%rdi, %r11
	jae	.Lfinish_row

	vmovsd	(%r9,%r11,8), %xmm4	# A[i][j]
	vmulsd	(%rcx,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmulsd	%xmm3, %xmm4, %xmm4	# A[i][j] * y_2[i]
	vmovsd	(%rdx,%r11,8), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%rdx,%r11,8)

	incq	%r11
	jmp	.Ltail_test

.Lfinish_row:
	vaddsd	(%rsi,%r10,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%r10,8)

	leaq	(%r9,%rdi,8), %r9	# advance A by one row
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lrow_loop

	vzeroupper
	ret
	.size	mvt, .-mvt

	.section .note.GNU-stack,"",@progbits
