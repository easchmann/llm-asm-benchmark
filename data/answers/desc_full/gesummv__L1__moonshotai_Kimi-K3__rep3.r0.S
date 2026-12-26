	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# System V AMD64 arguments:
	#   rdi  = n
	#   xmm0 = alpha
	#   xmm1 = beta
	#   rsi  = A
	#   rdx  = B
	#   rcx  = tmp
	#   r8   = x
	#   r9   = y

	pushq	%rbx
	pushq	%rbp
	pushq	%r12

	movq	%rdi, %r11
	shlq	$3, %r11		# r11 = row stride in bytes (n*8)

	movq	%rdi, %r12
	andq	$-4, %r12		# r12 = n rounded down to a multiple of 4

	movq	%rsi, %rbx		# rbx = &A[i][0]
	movq	%rdx, %rbp		# rbp = &B[i][0]
	xorq	%r10, %r10		# r10 = i = 0

.Lrow_loop:
	cmpq	%rdi, %r10
	jge	.Ldone

	vxorpd	%ymm4, %ymm4, %ymm4	# ymm4 = accumulator for A row . x
	vxorpd	%ymm5, %ymm5, %ymm5	# ymm5 = accumulator for B row . x
	xorq	%rax, %rax		# rax = j = 0

	# Vector loop: process 4 columns per iteration
.Lvec_loop:
	cmpq	%r12, %rax
	jge	.Lreduce
	vmovupd	(%rbx,%rax,8), %ymm2	# A[i][j..j+3]
	vmovupd	(%r8,%rax,8), %ymm3	# x[j..j+3]
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	(%rbp,%rax,8), %ymm6	# B[i][j..j+3]
	vmovupd	(%r8,%rax,8), %ymm7	# x[j..j+3]
	vmulpd	%ymm6, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm5, %ymm5
	addq	$4, %rax
	jmp	.Lvec_loop

	# Horizontal reduction of both accumulators
.Lreduce:
	vextractf128	$1, %ymm4, %xmm2
	vaddpd	%xmm2, %xmm4, %xmm4
	vunpckhpd	%xmm4, %xmm4, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4	# xmm4[0] = dot(A[i][:], x)

	vextractf128	$1, %ymm5, %xmm3
	vaddpd	%xmm3, %xmm5, %xmm5
	vunpckhpd	%xmm5, %xmm5, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5	# xmm5[0] = dot(B[i][:], x)

	# Scalar tail loop for remaining columns (n % 4)
.Ltail_loop:
	cmpq	%rdi, %rax
	jge	.Lfinish_row
	vmovsd	(%rbx,%rax,8), %xmm2
	vmulsd	(%r8,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	vmovsd	(%rbp,%rax,8), %xmm3
	vmulsd	(%r8,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5
	addq	$1, %rax
	jmp	.Ltail_loop

	# Store tmp[i] and y[i] = alpha*tmp[i] + beta*(B row . x)
.Lfinish_row:
	vmovsd	%xmm4, (%rcx,%r10,8)	# tmp[i] = A row . x
	vmulsd	%xmm0, %xmm4, %xmm2	# alpha * tmp[i]
	vmulsd	%xmm1, %xmm5, %xmm3	# beta  * (B row . x)
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r10,8)	# y[i]

	addq	%r11, %rbx		# advance to next row of A
	addq	%r11, %rbp		# advance to next row of B
	addq	$1, %r10
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
