	.text
	.p2align 4
	.globl	mvt
	.type	mvt, @function
mvt:
	# RAX = rows remaining
	# R10 = B = 8*n, the row stride and vector size in bytes
	# R11 = V = 32*floor(n/4), end of full-vector processing
	movq	%rdi, %rax
	movq	%rdi, %r10
	shlq	$3, %r10
	movq	%r10, %r11
	andq	$-32, %r11

	.p2align 4
.Lrow_loop:
	# YMM0 holds four partial dot-product sums.
	vxorpd	%ymm0, %ymm0, %ymm0
	vbroadcastsd (%r8), %ymm1
	xorl	%edi, %edi		# RDI = current column byte offset

	cmpq	%r11, %rdi
	jae	.Lreduce

	.p2align 4
.Lvector_loop:
	vmovupd	(%r9,%rdi), %ymm2	# Four consecutive elements of A

	# Accumulate A[i,j:j+4] * y_1[j:j+4].
	vmulpd	(%rcx,%rdi), %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	# Update x2[j:j+4] with A[i,j:j+4] * y_2[i].
	vmulpd	%ymm2, %ymm1, %ymm3
	vmovupd	(%rdx,%rdi), %ymm2
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%rdi)

	addq	$32, %rdi
	cmpq	%r11, %rdi
	jb	.Lvector_loop

.Lreduce:
	# Reduce the four vector lanes to one scalar in XMM0.
	vextractf128 $1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	cmpq	%r10, %rdi
	jae	.Lrow_done

	.p2align 4
.Lscalar_tail:
	vmovsd	(%r9,%rdi), %xmm2

	# Add A[i,j] * y_1[j] to the row dot product.
	vmulsd	(%rcx,%rdi), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	# Update x2[j] using the same A element.
	vmulsd	%xmm1, %xmm2, %xmm3
	vaddsd	(%rdx,%rdi), %xmm3, %xmm3
	vmovsd	%xmm3, (%rdx,%rdi)

	addq	$8, %rdi
	cmpq	%r10, %rdi
	jb	.Lscalar_tail

.Lrow_done:
	# Complete x1[i] += dot(A[i,:], y_1).
	vaddsd	(%rsi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)

	addq	%r10, %r9		# Next row of A
	addq	$8, %rsi		# Next x1 element
	addq	$8, %r8			# Next y_2 element
	decq	%rax
	jne	.Lrow_loop

	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
