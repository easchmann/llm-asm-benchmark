	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	# ---------------- prologue ----------------
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp		# scratch frame; keeps rsp 16-byte aligned

	# scalar arguments (spilled to the frame; re-broadcast when needed)
	vmovsd	%xmm0, -64(%rbp)	# alpha
	vmovsd	%xmm1, -56(%rbp)	# beta

	# long-lived values
	movq	%rdi, %rbx		# rbx = n
	movq	%rsi, %r12		# r12 = A
	movq	24(%rbp), %r13		# r13 = x
	movq	16(%rbp), %r14		# r14 = w

	# ==================================================================
	# phase 1 :  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
	#   rdx = u1, rcx = v1, r8 = u2, r9 = v2  (incoming values)
	# ==================================================================
	leaq	(,%rbx,8), %r11		# r11 = 8*n = row stride of A, in bytes
	movq	%rbx, %rdi		# rows left
	movq	%r12, %rax		# rax = pointer to start of row i of A
	.p2align 4
.Lp1row:
	leaq	(%rax,%r11,1), %rsi	# rsi = one past the end of the current row
	vbroadcastsd (%rdx), %ymm1	# u1[i]
	vbroadcastsd (%r8), %ymm2	# u2[i]
	leaq	32(%rax), %r10
	cmpq	%rsi, %r10
	ja	.Lp1sca			# fewer than 4 elements -> scalar
	.p2align 4
.Lp1vec:
	vmovupd	(%rax), %ymm0		# A[i][j..j+3]
	vmovupd	(%rcx), %ymm3		# v1[j..j+3]
	vmulpd	%ymm1, %ymm3, %ymm3	# u1[i]*v1[j..]
	vaddpd	%ymm3, %ymm0, %ymm0	# A + u1*v1
	vmovupd	(%r9), %ymm3		# v2[j..j+3]
	vmulpd	%ymm2, %ymm3, %ymm3	# u2[i]*v2[j..]
	vaddpd	%ymm3, %ymm0, %ymm0	# (A + u1*v1) + u2*v2
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	addq	$32, %rcx
	addq	$32, %r9
	leaq	32(%rax), %r10
	cmpq	%rsi, %r10
	jbe	.Lp1vec
.Lp1sca:
	cmpq	%rsi, %rax
	jae	.Lp1next
	vmovsd	(%rax), %xmm0
	vmovsd	(%rcx), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3	# u1[i]*v1[j]
	vaddsd	%xmm3, %xmm0, %xmm0	# A + u1*v1
	vmovsd	(%r9), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3	# u2[i]*v2[j]
	vaddsd	%xmm3, %xmm0, %xmm0	# (A + u1*v1) + u2*v2
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	addq	$8, %rcx
	addq	$8, %r9
	jmp	.Lp1sca
.Lp1next:
	addq	$8, %rdx			# u1[i+1]
	addq	$8, %r8			# u2[i+1]
	subq	%r11, %rcx			# v1 pointer back to v1[0]
	subq	%r11, %r9			# v2 pointer back to v2[0]
	decq	%rdi				# next row
	jnz	.Lp1row

	# ==================================================================
	# phase 2 :  x[i] += beta * A[j*n+i] * y[j]
	#   loops are flipped (outer j, inner i) so that A is walked row-wise;
	#   for each x[i] the n contributions are still added in growing j order.
	# ==================================================================
	movq	24(%rbp), %r13		# r13 = x
	movq	32(%rbp), %r9		# r9  = y (running pointer)
	vbroadcastsd -56(%rbp), %ymm1	# beta
	movq	%rbx, %rdi		# values of j left
	movq	%r12, %rax		# rax = pointer to row j of A
	.p2align 4
.Lp2row:
	movq	%r13, %rcx		# rcx = x + 0 (reset for every j)
	leaq	(%rax,%rbx,8), %rsi	# rsi = one past the end of row j of A
	vbroadcastsd (%r9), %ymm2	# y[j]
	leaq	32(%rax), %r10
	cmpq	%rsi, %r10
	ja	.Lp2sca
	.p2align 4
.Lp2vec:
	vmovupd	(%rax), %ymm3		# A[j*n+i..]
	vmulpd	%ymm1, %ymm3, %ymm3	# beta*A
	vmulpd	%ymm2, %ymm3, %ymm3	# (beta*A)*y[j]
	vmovupd	(%rcx), %ymm0		# x[i..]
	vaddpd	%ymm3, %ymm0, %ymm0	# x + ...
	vmovupd	%ymm0, (%rcx)
	addq	$32, %rax
	addq	$32, %rcx
	leaq	32(%rax), %r10
	cmpq	%rsi, %r10
	jbe	.Lp2vec
.Lp2sca:
	cmpq	%rsi, %rax
	jae	.Lp2next
	vmovsd	(%rax), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3	# beta*A
	vmulsd	%xmm2, %xmm3, %xmm3	# (beta*A)*y[j]
	vmovsd	(%rcx), %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx)
	addq	$8, %rax
	addq	$8, %rcx
	jmp	.Lp2sca
.Lp2next:
	addq	$8, %r9			# y[j+1]
	decq	%rdi			# next j
	jnz	.Lp2row

	# ==================================================================
	# phase 3 :  x[i] += z[i]
	# ==================================================================
	movq	24(%rbp), %r13		# r13 = x
	movq	40(%rbp), %r9		# r9  = z
	leaq	(%r13,%rbx,8), %rsi	# rsi = x + n  (one past the end)
	movq	%r13, %rax		# rax = x + i
	movq	%r9, %rcx		# rcx = z + i
	leaq	32(%rax), %r10
	cmpq	%rsi, %r10
	ja	.Lp3sca
	.p2align 4
.Lp3vec:
	vmovupd	(%rax), %ymm0
	vmovupd	(%rcx), %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	addq	$32, %rcx
	leaq	32(%rax), %r10
	cmpq	%rsi, %r10
	jbe	.Lp3vec
.Lp3sca:
	cmpq	%rsi, %rax
	jae	.Lp3done
	vmovsd	(%rax), %xmm0
	vmovsd	(%rcx), %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	addq	$8, %rcx
	jmp	.Lp3sca
.Lp3done:

	# ==================================================================
	# phase 4 :  w[i] += alpha * A[i*n+j] * x[j]
	#   the four lane products of a chunk are added to w[i] in strictly
	#   growing j order (j, j+1, j+2, j+3), preserving the C roundings.
	# ==================================================================
	vbroadcastsd -64(%rbp), %ymm1	# alpha
	movq	%rbx, %rdi		# rows left
	movq	%r12, %rax		# rax = pointer to row i of A
	movq	%r14, %rdx		# rdx = pointer to w[i]
	.p2align 4
.Lp4row:
	movq	%r13, %rcx		# rcx = x + 0 (reset for every i)
	leaq	(%rax,%rbx,8), %rsi	# rsi = one past the end of row i of A
	vmovsd	(%rdx), %xmm4		# running value of w[i]
	leaq	32(%rax), %r10
	cmpq	%rsi, %r10
	ja	.Lp4sca
	.p2align 4
.Lp4vec:
	vmovupd	(%rax), %ymm2		# A[i*n+j..]
	vmulpd	%ymm1, %ymm2, %ymm2	# alpha*A[i*n+j..]
	vmovupd	(%rcx), %ymm3		# x[j..]
	vmulpd	%ymm3, %ymm2, %ymm0	# (alpha*A)*x
	# derive all four lanes first (ymm0 upper half must survive extracts)
	vunpckhpd %xmm0, %xmm0, %xmm6	# lane 1 -> xmm6
	vextractf128 $1, %ymm0, %xmm3	# lanes 2,3 -> xmm3
	vunpckhpd %xmm3, %xmm3, %xmm5	# lane 3 -> xmm5
	# ordered reduction: j, j+1, j+2, j+3
	vaddsd	%xmm0, %xmm4, %xmm4	# + j
	vaddsd	%xmm6, %xmm4, %xmm4	# + j+1
	vaddsd	%xmm3, %xmm4, %xmm4	# + j+2
	vaddsd	%xmm5, %xmm4, %xmm4	# + j+3
	addq	$32, %rax
	addq	$32, %rcx
	leaq	32(%rax), %r10
	cmpq	%rsi, %r10
	jbe	.Lp4vec
.Lp4sca:
	cmpq	%rsi, %rax
	jae	.Lp4next
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2	# alpha*A
	vmovsd	(%rcx), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2	# (alpha*A)*x[j]
	vaddsd	%xmm2, %xmm4, %xmm4
	addq	$8, %rax
	addq	$8, %rcx
	jmp	.Lp4sca
.Lp4next:
	vmovsd	%xmm4, (%rdx)		# store w[i]
	addq	$8, %rdx		# w[i+1]
	decq	%rdi			# next row
	jnz	.Lp4row

	# ---------------- epilogue ----------------
	vzeroupper
	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gemver, .-gemver

	.section .note.GNU-stack,"",@progbits
