	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	56(%rsp), %r11			# r (7th argument, on stack)

	movq	%rdi, %rbx			# rbx = m
	movq	%rsi, %rbp			# rbp = n
	movq	%rdx, %r12			# r12 = A
	movq	%rcx, %r13			# r13 = s
	movq	%r8,  %r14			# r14 = q
	movq	%r9,  %r15			# r15 = p

	leaq	(,%rbx,8), %rdi			# rdi = mbytes  = 8*m
	movq	%rdi, %rsi
	andq	$-32, %rsi			# rsi = m4bytes = 8*(m & ~3)
	movq	%r12, %r10			# r10 = A row cursor

	# -------- Phase 1: zero s[0 .. m-1] --------
	vxorpd	%ymm3, %ymm3, %ymm3
	xorq	%rax, %rax			# rax = byte offset 8*j
.Lzvec:
	cmpq	%rsi, %rax
	jae	.Lzvec_done
	vmovupd	%ymm3, (%r13,%rax)		# s[j..j+3] = 0
	addq	$32, %rax
	jmp	.Lzvec
.Lzvec_done:
.Lztail:
	cmpq	%rdi, %rax
	jae	.Lztail_done
	movq	$0, (%r13,%rax)			# s[j] = 0
	addq	$8, %rax
	jmp	.Lztail
.Lztail_done:

	# -------- Phase 2: one fused pass over A --------
	xorq	%rcx, %rcx			# rcx = i = 0
.Lrow:
	cmpq	%rbp, %rcx
	jae	.Ldone
	vxorpd	%ymm0, %ymm0, %ymm0		# 4-lane q[i] accumulator
	vxorpd	%xmm2, %xmm2, %xmm2		# scalar tail q[i] accumulator
	vbroadcastsd (%r11,%rcx,8), %ymm1	# r[i] in all 4 lanes (xmm1 low = scalar)
	xorq	%rax, %rax

	# vector part: 4 columns per iteration
.Lcvec:
	cmpq	%rsi, %rax
	jae	.Lcvec_done
	vmovupd	(%r10,%rax), %ymm6		# A[i][j..j+3]
	vmulpd	%ymm1, %ymm6, %ymm7		#   * r[i]
	vaddpd	(%r13,%rax), %ymm7, %ymm7	#   + s[j..j+3]
	vmovupd	%ymm7, (%r13,%rax)		# s[j..j+3] updated
	vmulpd	(%r15,%rax), %ymm6, %ymm6	# A[i][j..j+3] * p[j..j+3]
	vaddpd	%ymm6, %ymm0, %ymm0		# q[i] partial sums
	addq	$32, %rax
	jmp	.Lcvec
.Lcvec_done:

	# scalar tail: m % 4 leftover columns (0..3 iterations)
.Lctail:
	cmpq	%rdi, %rax
	jae	.Lctail_done
	vmovsd	(%r10,%rax), %xmm6		# A[i][j]
	vmulsd	%xmm1, %xmm6, %xmm7		#   * r[i]
	vaddsd	(%r13,%rax), %xmm7, %xmm7	#   + s[j]
	vmovsd	%xmm7, (%r13,%rax)		# s[j] updated
	vmulsd	(%r15,%rax), %xmm6, %xmm6	# A[i][j] * p[j]
	vaddsd	%xmm6, %xmm2, %xmm2		# q[i] tail sum
	addq	$8, %rax
	jmp	.Lctail
.Lctail_done:

	# reduce ymm0 (4 lanes) + xmm2 (tail) and store q[i]
	vextractf128 $1, %ymm0, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm4		# two pairwise lane sums
	vunpckhpd %xmm4, %xmm4, %xmm5		# high double of xmm4
	vaddsd	%xmm5, %xmm4, %xmm4		# total of 4 lanes
	vaddsd	%xmm2, %xmm4, %xmm4		# + scalar tail sum
	vmovsd	%xmm4, (%r14,%rcx,8)		# q[i]

	addq	%rdi, %r10			# advance to next row of A
	incq	%rcx
	jmp	.Lrow
.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
