	.text
	.globl	mvt
	.type	mvt, @function
	.p2align	4
mvt:
	# Arguments:
	#   rdi = n, rsi = x1, rdx = x2
	#   rcx = y_1, r8 = y_2, r9 = A
	#
	# Process one matrix row at a time.  Each row contributes to one
	# element of x1 and, after multiplication by y_2[i], to all of x2.

	movq	%rdi, %r10		# number of rows remaining
	movq	%rdi, %r11
	shlq	$3, %r11		# bytes in one matrix row

	andq	$-4, %rdi
	shlq	$3, %rdi		# byte offset of the scalar tail

	.p2align	4
.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0	# vector dot-product accumulator
	vbroadcastsd	(%r8), %ymm1	# y_2[i]
	xorl	%eax, %eax		# byte offset within the row

	.p2align	4
.Lvector_loop:
	cmpq	%rdi, %rax
	jae	.Lreduce_sum

	# Load A[i,j:j+4] once and use it for both output vectors.
	vmovupd	(%r9,%rax), %ymm2
	vmovupd	(%rcx,%rax), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	vmovupd	(%rdx,%rax), %ymm4
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	vmovupd	%ymm4, (%rdx,%rax)

	addq	$32, %rax
	jmp	.Lvector_loop

.Lreduce_sum:
	# Horizontally reduce the four double-precision accumulators.
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	# Handle the remaining zero to three columns.
	.p2align	4
.Lscalar_loop:
	cmpq	%r11, %rax
	jae	.Lrow_done

	vmovsd	(%r9,%rax), %xmm2
	vmovapd	%xmm2, %xmm4
	vmulsd	(%rcx,%rax), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	vmulsd	(%r8), %xmm4, %xmm4
	vaddsd	(%rdx,%rax), %xmm4, %xmm4
	vmovsd	%xmm4, (%rdx,%rax)

	addq	$8, %rax
	jmp	.Lscalar_loop

.Lrow_done:
	# Add this row's dot product to the initial value of x1[i].
	vaddsd	(%rsi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)

	addq	%r11, %r9		# next row of A
	addq	$8, %r8			# next element of y_2
	addq	$8, %rsi		# next element of x1
	decq	%r10
	jnz	.Lrow_loop

	vzeroupper
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
