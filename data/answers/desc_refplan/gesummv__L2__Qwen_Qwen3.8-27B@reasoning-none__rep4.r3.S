	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Save callee-saved registers we will use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Arguments (System V, x86-64):
	# rdi = n
	# rsi = A (row-major n x n)
	# rdx = B (row-major n x n)
	# rcx = tmp
	# r8  = x
	# r9  = y
	# xmm0 = alpha
	# xmm1 = beta

	# Save n and compute aligned count
	movq	%rdi, %r10		# r10 = n
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & -4 (largest multiple of 4 <= n)

	# i = 0
	movq	$0, %r11		# row index

	# Pointers to current rows of A and B
	movq	%rsi, %rbx		# rbx = A + 0
	movq	%rdx, %r12		# r12 = B + 0

row_loop:
	cmpq	%r10, %r11
	je	.end_outer

	# Accumulators for this row
	vxorps	%ymm2, %ymm2, %ymm2	# ymm2 = 0 (A dot x partial)
	vxorps	%ymm3, %ymm3, %ymm3	# ymm3 = 0 (B dot x partial)

	# j = 0
	movq	$0, %r13

vec_loop:
	cmpq	%rax, %r13
	je	.Lvec_done

	# offset in bytes for column j is 8*j
	lea	(%r8, %r13, 8), %r14	# &x[j]
	vmovupd	(%r14), %ymm4		# ymm4 = x[j..j+3]

	# A row elements
	lea	(%rbx, %r13, 8), %r15	# &A[i][j]
	vmovupd	(%r15), %ymm5		# ymm5 = A[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5	# ymm5 = A * x
	vaddpd	%ymm5, %ymm2, %ymm2	# ymm2 += A * x

	# B row elements
	lea	(%r12, %r13, 8), %r15	# &B[i][j]
	vmovupd	(%r15), %ymm5		# ymm5 = B[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5	# ymm5 = B * x
	vaddpd	%ymm5, %ymm3, %ymm3	# ymm3 += B * x

	addq	$4, %r13
	jmp	vec_loop

.Lvec_done:
	# Scalar tail for columns n_aligned .. n-1
	cmpq	%r10, %r13
	je	.Lscalar_done

.Lscalar_loop:
	cmpq	%r10, %r13
	je	.Lscalar_done

	lea	(%r8, %r13, 8), %r14
	vmovsd	(%r14), %xmm4		# x[j]

	lea	(%rbx, %r13, 8), %r15
	vmovsd	(%r15), %xmm5		# A[i][j]
	vmulpd	%xmm4, %xmm5, %xmm5	# A * x
	vaddpd	%xmm5, %xmm2, %xmm2	# ymm2[0] += A*x

	lea	(%r12, %r13, 8), %r15
	vmovsd	(%r15), %xmm5		# B[i][j]
	vmulpd	%xmm4, %xmm5, %xmm5	# B * x
	vaddpd	%xmm5, %xmm3, %xmm3	# ymm3[0] += B*x

	addq	$1, %r13
	jmp	.Lscalar_loop

.Lscalar_done:
	# Reduce ymm2 to scalar in low 64 bits (xmm2)
	vextractf128	$1, %ymm2, %xmm5	# xmm5 = [a2, a3]
	vaddpd	%xmm5, %xmm2, %xmm2	# xmm2 = [a0+a2, a1+a3]
	vshufpd	$0x01, %xmm2, %xmm2, %xmm5	# xmm5 = [a1+a3, a0+a2, a1+a3, a0+a2]
	vaddpd	%xmm2, %xmm5, %xmm2	# xmm2[0] = a0+a1+a2+a3

	# Reduce ymm3 to scalar in low 64 bits (xmm3)
	vextractf128	$1, %ymm3, %xmm5	# xmm5 = [b2, b3]
	vaddpd	%xmm5, %xmm3, %xmm3	# xmm3 = [b0+b2, b1+b3]
	vshufpd	$0x01, %xmm3, %xmm3, %xmm5	# xmm5 = [b1+b3, b0+b2, b1+b3, b0+b2]
	vaddpd	%xmm3, %xmm5, %xmm3	# xmm3[0] = b0+b1+b2+b3

	# Store tmp[i] = A sum
	lea	(%rcx, %r11, 8), %r14
	vmovsd	%xmm2, (%r14)

	# y[i] = alpha * A_sum + beta * B_sum
	vmulsd	%xmm0, %xmm2, %xmm5	# xmm5 = alpha * A_sum
	vmulsd	%xmm1, %xmm3, %xmm3	# xmm3 = beta * B_sum
	vaddsd	%xmm3, %xmm5, %xmm5	# xmm5 = alpha*A_sum + beta*B_sum

	lea	(%r9, %r11, 8), %r14
	vmovsd	%xmm5, (%r14)

	# Advance row pointers by 8 * n
	movq	%r10, %r15
	imulq	$8, %r15
	addq	%r15, %rbx
	addq	%r15, %r12

	addq	$1, %r11
	jmp	row_loop

.end_outer:
	vzeroupper

	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size gesummv, .-gesummv
