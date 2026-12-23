/*
 * gemver — x86-64 / AVX implementation (GNU as, AT&T syntax, SysV AMD64)
 *
 *   A = A + u1 v1^T + u2 v2^T
 *   x = x + beta * A^T y + z
 *   w = w + alpha * A x
 *
 * Entry arguments:  n=%rdi  alpha=%xmm0  beta=%xmm1  A=%rsi  u1=%rdx  v1=%rcx
 *                   u2=%r8  v2=%r9  w=[rsp+8]  x=[rsp+16]  y=[rsp+24]  z=[rsp+32]
 *
 * No FMA is used: every multiply and every add is a separate rounded
 * operation in exactly the order of the C expressions.  Inner reductions run
 * in strictly ascending index order, so the results match a straightforward
 * scalar reference.  All array accesses are unaligned-safe and stay in range.
 */

	.text
	.globl	gemver
	.type	gemver, @function

gemver:
	# ---------- prologue ----------
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp		# (%rsp)=alpha, 8(%rsp)=beta, 16(%rsp) spare

	# ---------- register map ----------
	movq	%rdi, %rbx		# rbx  = n
	leaq	(,%rbx,8), %rbp		# rbp  = rowBytes = 8*n
	movq	%rsi, %r12		# r12  = A
	movq	80(%rsp), %r13		# r13  = w
	movq	88(%rsp), %r14		# r14  = x
	movq	96(%rsp), %r15		# r15  = y
	movq	104(%rsp), %r10		# r10  = z

	vmovsd	%xmm0, (%rsp)		# spill alpha
	vmovsd	%xmm1, 8(%rsp)		# spill beta

	testq	%rbx, %rbx		# n >= 1 by contract, but be safe
	jz	.Lepilogue

	# ==================================================================
	# PHASE 1:  A[i,j] = (A[i,j] + u1[i]*v1[j]) + u2[i]*v2[j]
	# ==================================================================
	movq	%rcx, %rsi		# rsi = v1 base
	movq	%r9, %rdi		# rdi = v2 base
	movq	%r8, %rcx		# rcx = &u2[i] walker
					# rdx = &u1[i] walker
	movq	%rbx, %r8
	andq	$-4, %r8		# r8  = mv = n & ~3 (vector limit)

	xorq	%r9, %r9		# i = 0
	movq	%r12, %rax		# rax = A + i*rowBytes

	.p2align 4
.Lp1row:
	vbroadcastsd	(%rdx), %ymm0		# u1[i] -> all lanes
	vbroadcastsd	(%rcx), %ymm1		# u2[i] -> all lanes

	xorq	%r11, %r11			# j = 0
	cmpq	%r8, %r11
	jge	.Lp1tail

	.p2align 4
.Lp1vec:
	vmovupd	(%rax,%r11,8), %ymm2		# A[i, j..j+3]
	vmovupd	(%rsi,%r11,8), %ymm3		# v1[j..j+3]
	vmovupd	(%rdi,%r11,8), %ymm4		# v2[j..j+3]
	vmulpd	%ymm0, %ymm3, %ymm5		# u1[i]*v1[j..]
	vaddpd	%ymm5, %ymm2, %ymm2		# A + u1*v1
	vmulpd	%ymm1, %ymm4, %ymm5		# u2[i]*v2[j..]
	vaddpd	%ymm5, %ymm2, %ymm2		# (A + u1*v1) + u2*v2
	vmovupd	%ymm2, (%rax,%r11,8)
	addq	$4, %r11
	cmpq	%r8, %r11
	jl	.Lp1vec

.Lp1tail:
	cmpq	%rbx, %r11
	jge	.Lp1next
.Lp1tailloop:
	vmovsd	(%rax,%r11,8), %xmm2		# A[i,j]
	vmulsd	(%rsi,%r11,8), %xmm0, %xmm5	# u1[i]*v1[j]
	vaddsd	%xmm5, %xmm2, %xmm2		# A + u1*v1
	vmulsd	(%rdi,%r11,8), %xmm1, %xmm5	# u2[i]*v2[j]
	vaddsd	%xmm5, %xmm2, %xmm2		# ... + u2*v2
	vmovsd	%xmm2, (%rax,%r11,8)
	addq	$1, %r11
	cmpq	%rbx, %r11
	jl	.Lp1tailloop

.Lp1next:
	addq	%rbp, %rax			# next row of A
	addq	$8, %rdx			# &u1[i+1]
	addq	$8, %rcx			# &u2[i+1]
	addq	$1, %r9
	cmpq	%rbx, %r9
	jl	.Lp1row

	# ==================================================================
	# PHASE 2:  x[j] = (x[j] + beta * sum_i y[i]*A[i,j]) + z[j]
	# Lanes are columns; each lane = its own scalar accumulator in i order.
	# ==================================================================
	vbroadcastsd	8(%rsp), %ymm13		# beta in all 4 lanes

					# r8 still = mv = n & ~3
	xorq	%r9, %r9			# j0 = 0
	cmpq	%r8, %r9
	jge	.Lp2tail

	.p2align 4
.Lp2vec:
	vxorpd	%ymm6, %ymm6, %ymm6		# s[0..3] = +0.0
	leaq	(%r12,%r9,8), %rax		# &A[0, j0]
	movq	%r15, %rsi			# &y[0]
	movq	%rbx, %r11			# i = n

	.p2align 4
.Lp2row:
	vbroadcastsd	(%rsi), %ymm5		# y[i]
	vmovupd	(%rax), %ymm2			# A[i, j0..j0+3]
	vmulpd	%ymm5, %ymm2, %ymm3		# y[i] * A[i, j0..]
	vaddpd	%ymm3, %ymm6, %ymm6		# s += term   (i ascending)
	addq	%rbp, %rax			# next row of A
	addq	$8, %rsi			# &y[i+1]
	subq	$1, %r11
	jnz	.Lp2row

	vmulpd	%ymm13, %ymm6, %ymm6		# beta * s
	vmovupd	(%r14,%r9,8), %ymm3		# x[j0..j0+3]
	vaddpd	%ymm6, %ymm3, %ymm3		# x + beta*s
	vmovupd	(%r10,%r9,8), %ymm4		# z[j0..j0+3]
	vaddpd	%ymm4, %ymm3, %ymm3		# ... + z
	vmovupd	%ymm3, (%r14,%r9,8)

	addq	$4, %r9
	cmpq	%r8, %r9
	jl	.Lp2vec

	# ---- scalar columns j = mv .. n-1 ----
.Lp2tail:
	cmpq	%rbx, %r8
	jge	.Lp2done

.Lp2col:
	vxorpd	%xmm6, %xmm6, %xmm6		# s = +0.0
	leaq	(%r12,%r8,8), %rax		# &A[0, j]
	movq	%r15, %rsi			# &y[0]
	movq	%rbx, %r11			# i = n

.Lp2row2:
	vmovsd	(%rsi), %xmm5			# y[i]
	vmulsd	(%rax), %xmm5, %xmm3		# y[i] * A[i,j]
	vaddsd	%xmm3, %xmm6, %xmm6
	addq	%rbp, %rax
	addq	$8, %rsi
	subq	$1, %r11
	jnz	.Lp2row2

	vmulsd	%xmm13, %xmm6, %xmm6		# beta * s  (lane 0 of the broadcast)
	vmovsd	(%r14,%r8,8), %xmm3		# x[j]
	vaddsd	%xmm6, %xmm3, %xmm3
	vmovsd	(%r10,%r8,8), %xmm4		# z[j]
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r14,%r8,8)

	addq	$1, %r8
	cmpq	%rbx, %r8
	jl	.Lp2col

.Lp2done:

	# ==================================================================
	# PHASE 3:  w[i] = w[i] + alpha * sum_j A[i,j]*x[j]
	# Scalar inner loop in ascending j: keeps the reduction exactly in
	# index order (a lane/column reduction would change the rounding).
	# ==================================================================
	vbroadcastsd	(%rsp), %ymm12		# alpha in all lanes

	xorq	%r9, %r9			# i = 0
	movq	%r12, %rax			# A row walker
	movq	%r13, %r11			# w walker

	.p2align 4
.Lp3row:
	vxorpd	%xmm2, %xmm2, %xmm2		# s = +0.0
	movq	%rax, %rsi			# &A[i,0]
	movq	%r14, %rdi			# &x[0]
	movq	%rbx, %r8			# j = n

	.p2align 4
.Lp3col:
	vmovsd	(%rsi), %xmm3			# A[i,j]
	vmulsd	(%rdi), %xmm3, %xmm3		# A[i,j]*x[j]
	vaddsd	%xmm3, %xmm2, %xmm2		# s += term  (j ascending)
	addq	$8, %rsi
	addq	$8, %rdi
	subq	$1, %r8
	jnz	.Lp3col

	vmulsd	%xmm12, %xmm2, %xmm2		# alpha * s
	vmovsd	(%r11), %xmm4			# w[i]
	vaddsd	%xmm2, %xmm4, %xmm4		# w[i] + alpha*s
	vmovsd	%xmm4, (%r11)

	addq	%rbp, %rax			# next row of A
	addq	$8, %r11			# &w[i+1]
	addq	$1, %r9
	cmpq	%rbx, %r9
	jl	.Lp3row

	# ---------- epilogue ----------
.Lepilogue:
	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
