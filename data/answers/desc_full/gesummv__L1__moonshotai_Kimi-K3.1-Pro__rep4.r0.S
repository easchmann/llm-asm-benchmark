	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# Arguments:
	#   rdi   = n, also used as the remaining row count
	#   xmm0  = alpha
	#   xmm1  = beta
	#   rsi   = A, advanced one row at a time
	#   rdx   = B, advanced one row at a time
	#   rcx   = tmp, advanced one element at a time
	#   r8    = x
	#   r9    = y, advanced one element at a time

	pushq	%rbx
	movq	%rdi, %r10		# r10 = original n
	movq	%rdi, %r11
	salq	$3, %r11		# r11 = row stride in bytes
	movq	%rdi, %rbx
	andq	$-4, %rbx		# rbx = n rounded down to a multiple of 4

	.p2align 4
.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2	# vector sum for A * x
	vxorpd	%ymm3, %ymm3, %ymm3	# vector sum for B * x
	xorl	%eax, %eax		# j = 0

	cmpq	%rbx, %rax
	jae	.Lreduce_sums

	.p2align 4
.Lvector_loop:
	vmovupd	(%r8,%rax,8), %ymm4	# x[j:j+4]

	vmovupd	(%rsi,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	(%rdx,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$4, %rax
	cmpq	%rbx, %rax
	jb	.Lvector_loop

.Lreduce_sums:
	# Reduce the four lanes of the A accumulator to xmm2[0].
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	# Reduce the four lanes of the B accumulator to xmm3[0].
	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vpermilpd	$1, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	cmpq	%r10, %rax
	jae	.Lfinish_row

	.p2align 4
.Lscalar_tail:
	vmovsd	(%r8,%rax,8), %xmm4	# x[j]

	vmovsd	(%rsi,%rax,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmovsd	(%rdx,%rax,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	incq	%rax
	cmpq	%r10, %rax
	jb	.Lscalar_tail

.Lfinish_row:
	vmovsd	%xmm2, (%rcx)		# tmp[i] = sum(A[i][j] * x[j])
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * tmp[i]
	vmulsd	%xmm1, %xmm3, %xmm3	# beta * sum(B[i][j] * x[j])
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)

	addq	%r11, %rsi		# advance to the next row of A
	addq	%r11, %rdx		# advance to the next row of B
	addq	$8, %rcx
	addq	$8, %r9

	decq	%rdi
	jne	.Lrow_loop

	vzeroupper
	popq	%rbx
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
