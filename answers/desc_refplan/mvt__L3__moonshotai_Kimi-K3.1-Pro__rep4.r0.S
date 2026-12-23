	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# rax = n rounded down to a multiple of four.
	movq	%rdi, %rax
	andq	$-4, %rax

	# r10 = row index i; r9 = address of A[i][0].
	xorl	%r10d, %r10d

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2
	vbroadcastsd	(%r8,%r10,8), %ymm3
	xorl	%r11d, %r11d

.Lvector_loop:
	cmpq	%rax, %r11
	jge	.Lvector_done

	# Load four elements of the current row.
	vmovupd	(%r9,%r11,8), %ymm4

	# Accumulate A[i][j] * y_1[j] in four lanes.
	vmulpd	(%rcx,%r11,8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	# x2[j] += A[i][j] * y_2[i].
	vmulpd	%ymm3, %ymm4, %ymm5
	vaddpd	(%rdx,%r11,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%rdx,%r11,8)

	addq	$4, %r11
	jmp	.Lvector_loop

.Lvector_done:
	# Reduce the four dot-product lanes to a scalar in xmm2.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

.Lscalar_loop:
	cmpq	%rdi, %r11
	jge	.Lrow_done

	vmovsd	(%r9,%r11,8), %xmm4

	# Add the tail contribution to the row dot product.
	vmulsd	(%rcx,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	# Handle the same tail element for the transpose product.
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	(%rdx,%r11,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rdx,%r11,8)

	incq	%r11
	jmp	.Lscalar_loop

.Lrow_done:
	# x1[i] += dot(A[i][:], y_1).
	vaddsd	(%rsi,%r10,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%r10,8)

	# Advance to the next row of A.
	leaq	(%r9,%rdi,8), %r9
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow_loop

	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
