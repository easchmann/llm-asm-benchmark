	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# rdi = n, rsi = x1, rdx = x2
	# rcx = y_1, r8 = y_2, r9 = current row of A

	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to a multiple of 4
	xorl	%r10d, %r10d		# r10 = row index i

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# four-lane dot-product accumulator
	vbroadcastsd	(%r8,%r10,8), %ymm3	# y_2[i]
	xorl	%r11d, %r11d		# r11 = column index j

.Lvector_loop:
	cmpq	%rax, %r11
	jge	.Lreduce

	vmovupd	(%r9,%r11,8), %ymm4	# A[i][j..j+3]
	vmovupd	(%rcx,%r11,8), %ymm5	# y_1[j..j+3]
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmulpd	%ymm3, %ymm4, %ymm4	# A[i][j..j+3] * y_2[i]
	vmovupd	(%rdx,%r11,8), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rdx,%r11,8)

	addq	$4, %r11
	jmp	.Lvector_loop

.Lreduce:
	# Reduce the four lanes of ymm2 to a scalar in the low lane of xmm2.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

.Lscalar_loop:
	cmpq	%rdi, %r11
	jge	.Lrow_done

	vmovsd	(%r9,%r11,8), %xmm4	# A[i][j]
	vmulsd	(%rcx,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmulsd	%xmm3, %xmm4, %xmm4	# A[i][j] * y_2[i]
	vaddsd	(%rdx,%r11,8), %xmm4, %xmm5
	vmovsd	%xmm5, (%rdx,%r11,8)

	incq	%r11
	jmp	.Lscalar_loop

.Lrow_done:
	vaddsd	(%rsi,%r10,8), %xmm2, %xmm4
	vmovsd	%xmm4, (%rsi,%r10,8)

	leaq	(%r9,%rdi,8), %r9	# advance A by one row (8*n bytes)
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow_loop

	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
