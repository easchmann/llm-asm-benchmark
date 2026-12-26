	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to a multiple of 4
	xorq	%r10, %r10		# r10 = i

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# row/y_1 dot-product accumulator
	vbroadcastsd	(%r8,%r10,8), %ymm3	# y_2[i]
	xorq	%r11, %r11		# r11 = j

.Lvector_test:
	cmpq	%rax, %r11
	jae	.Lreduce

	vmovupd	(%r9,%r11,8), %ymm4	# A[i][j..j+3]

	vmulpd	(%rcx,%r11,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2	# accumulate A[i][j] * y_1[j]

	vmulpd	%ymm3, %ymm4, %ymm5	# A[i][j] * y_2[i]
	vaddpd	(%rdx,%r11,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%rdx,%r11,8)	# x2[j] += contribution

	addq	$4, %r11
	jmp	.Lvector_test

.Lreduce:
	vextractf128	$1, %ymm2, %xmm0
	vaddpd	%xmm0, %xmm2, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# scalar dot-product in xmm0

.Lscalar_test:
	cmpq	%rdi, %r11
	jae	.Lstore_x1

	vmovsd	(%r9,%r11,8), %xmm4	# A[i][j]

	vmulsd	(%rcx,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0	# accumulate A[i][j] * y_1[j]

	vmulsd	%xmm3, %xmm4, %xmm5	# A[i][j] * y_2[i]
	vaddsd	(%rdx,%r11,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%rdx,%r11,8)

	incq	%r11
	jmp	.Lscalar_test

.Lstore_x1:
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)

	leaq	(%r9,%rdi,8), %r9	# advance to the next row of A
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lrow_loop

	vzeroupper
	ret
	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
