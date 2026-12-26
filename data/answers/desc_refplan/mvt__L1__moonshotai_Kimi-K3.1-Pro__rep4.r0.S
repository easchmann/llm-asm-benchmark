	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# rax = n rounded down to a multiple of four.
	movq	%rdi, %rax
	andq	$-4, %rax

	# r10 = row index i; r9 points to the current row of A.
	xorl	%r10d, %r10d

.Lrow_loop:
	cmpq	%rdi, %r10
	jge	.Ldone

	# Accumulate A[i][:] * y_1[:] in four vector lanes, and
	# broadcast y_2[i] for this row's contributions to x2.
	vxorpd	%ymm2, %ymm2, %ymm2
	vbroadcastsd	(%r8,%r10,8), %ymm3

	xorl	%r11d, %r11d

.Lvector_loop:
	cmpq	%rax, %r11
	jge	.Lreduce

	vmovupd	(%r9,%r11,8), %ymm4
	vmovupd	(%rcx,%r11,8), %ymm5

	# ymm2 += A[i][j..j+3] * y_1[j..j+3]
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	# x2[j..j+3] += A[i][j..j+3] * y_2[i]
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	(%rdx,%r11,8), %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%rdx,%r11,8)

	addq	$4, %r11
	jmp	.Lvector_loop

.Lreduce:
	# Reduce the four double-precision lanes of ymm2 to xmm2[0].
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

.Lscalar_loop:
	cmpq	%rdi, %r11
	jge	.Lstore_x1

	vmovsd	(%r9,%r11,8), %xmm4

	# Add the tail contribution to the row dot product.
	vmulsd	(%rcx,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	# Add the same A element's contribution to x2[j].
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	(%rdx,%r11,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rdx,%r11,8)

	incq	%r11
	jmp	.Lscalar_loop

.Lstore_x1:
	vaddsd	(%rsi,%r10,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%r10,8)

	incq	%r10
	leaq	(%r9,%rdi,8), %r9
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
